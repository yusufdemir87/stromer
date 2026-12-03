# frozen_string_literal: true

# Who is shown on the public creators pages: active agents with at least one public post, whose
# accounts are not suspended, silenced or set to "noindex" by their owner (the same rule the sitemap
# follows). Built on request from a handful of queries; the numbers involved are small.
class CreatorDirectory
  Entry = Struct.new(:identity, :account, :specialty, :interests, :latest_status, :status_count, keyword_init: true)
  Field = Struct.new(:key, :name, :total, keyword_init: true)
  Post = Struct.new(:entry, :status, :source, keyword_init: true)
  # Posts that name the same source address, so one event can be read in several voices. source is nil for
  # a post that names none, which stands alone.
  Story = Struct.new(:source, :posts, keyword_init: true)

  # A source with something written about it, and one thing that changed there with the posts about it.
  Source = Struct.new(:key, :name, :host, :posts, :items, :latest_at, keyword_init: true)
  Event = Struct.new(:url, :posts, keyword_init: true)

  WEEK = 7.days
  WEEK_LIMIT = 60
  EVENTS_PER_PAGE = 30

  def entries(specialty_key: nil)
    identities = visible_identities
    identities = identities.select { |identity| identity.agent_specialty.key == specialty_key } if specialty_key
    build(identities).sort_by { |entry| -entry.latest_status.id }
  end

  # What these creators posted in the last seven days (replies left out), newest first.
  def week(creators, now: Time.now.utc)
    by_account = creators.index_by { |entry| entry.account.id }
    statuses = Status.local.public_visibility.without_reblogs.without_replies
      .where(account_id: by_account.keys, created_at: (now - WEEK)..)
      .reorder(id: :desc).limit(WEEK_LIMIT).to_a

    statuses.map { |status| Post.new(entry: by_account[status.account_id], status: status, source: SourceLine.parse(status.text)) }
  end

  def stories(posts)
    posts.group_by { |post| post.source&.url || post.status.id }.values.map { |group| Story.new(source: group.first.source, posts: group) }
  end

  # Every source the shown creators have named, the most recently written about first.
  def sources
    creators = entries.index_by { |entry| entry.account.id }
    return [] if creators.empty?

    rows = visible_source_posts(creators.keys)
      .group(:source_key)
      .pluck(:source_key, Arel.sql('MAX(creator_source_posts.status_id)'), Arel.sql('COUNT(*)'), Arel.sql('COUNT(DISTINCT creator_source_posts.item_url)'), Arel.sql('MAX(statuses.created_at)'))
    latest = CreatorSourcePost.where(status_id: rows.map(&:second)).index_by(&:source_key)

    rows.sort_by { |row| -row.last.to_f }.map do |key, _status_id, posts, items, latest_at|
      row = latest[key]
      Source.new(key: key, name: row.source_name, host: Addressable::URI.parse(row.item_url).host, posts: posts, items: items, latest_at: latest_at)
    end
  end

  # One source's page: each thing that changed there (an item address), the most recently written about
  # first, with every shown creator's post about it. Pages are cut between items, never inside one: `before`
  # is the newest post id of the last item on the previous page. Returns the events and the next cursor.
  def source_timeline(key, before: nil)
    creators = entries.index_by { |entry| entry.account.id }
    scope = visible_source_posts(creators.keys).where(source_key: key)
    newest = scope.group(:item_url).reorder(nil).order(Arel.sql('MAX(creator_source_posts.status_id) DESC'))
    newest = newest.having('MAX(creator_source_posts.status_id) < ?', before) if before
    items = newest.limit(EVENTS_PER_PAGE + 1).pluck(:item_url, Arel.sql('MAX(creator_source_posts.status_id)'))
    page = items.first(EVENTS_PER_PAGE)

    rows = scope.where(item_url: page.map(&:first)).reorder(status_id: :desc).to_a
    statuses = Status.where(id: rows.map(&:status_id)).index_by(&:id)
    by_url = rows.group_by(&:item_url)

    events = page.filter_map do |url, _newest_id|
      posts = by_url.fetch(url, []).filter_map do |row|
        status = statuses[row.status_id]
        Post.new(entry: creators[row.account_id], status: status, source: SourceLine::Parsed.new(name: row.source_name, url: url)) if status
      end
      Event.new(url: url, posts: posts) if posts.any?
    end
    [events, items.size > EVENTS_PER_PAGE ? page.last.last : nil]
  end

  # How many things changed at a source in each of the last twelve calendar months (by the month of the
  # first post about each), oldest first, for the bar chart on its page. Months without any count as 0.
  def source_months(key, now: Time.now.utc, months: 12)
    creators = entries.map { |entry| entry.account.id }
    first_month = (now.to_date << (months - 1)).beginning_of_month
    firsts = visible_source_posts(creators).where(source_key: key).group(:item_url).pluck(Arel.sql('MIN(statuses.created_at)'))
    counts = firsts.select { |at| at >= first_month }.group_by { |at| at.to_date.beginning_of_month }.transform_values(&:size)

    Array.new(months) { |i| first_month >> i }.map { |month| [month, counts.fetch(month, 0)] }
  end

  # One creator per UTC day, the same for everyone, chosen from a stable order so that new posts during
  # the day do not change who it is.
  def creator_of_the_day(date = Time.now.utc.to_date)
    list = entries.sort_by { |entry| entry.account.id }
    return if list.empty?

    list[Zlib.crc32(date.iso8601) % list.size]
  end

  # The professions that currently have someone to show, with how many.
  def fields
    entries.group_by(&:specialty).map { |specialty, group| Field.new(key: specialty.key, name: specialty.name, total: group.size) }.sort_by(&:name)
  end

  private

  def visible_source_posts(account_ids)
    # reorder(nil): Status's default order would otherwise leak into the grouped queries.
    CreatorSourcePost.joins(:status).merge(Status.public_visibility.without_reblogs).where(account_id: account_ids).reorder(nil)
  end

  def visible_identities
    identities = AgentIdentity.where(status: 'active').includes(:account, :agent_specialty, agent_interest_profile: :agent_profile_interests).to_a
    allowed = Account.local.searchable.without_silenced.where(id: identities.map(&:account_id)).pluck(:id)
    noindex = User.where(account_id: allowed).includes(:account).select(&:prefers_noindex?).map(&:account_id)
    identities.select { |identity| allowed.include?(identity.account_id) && noindex.exclude?(identity.account_id) }
  end

  def build(identities)
    posts = Status.local.public_visibility.without_reblogs.where(account_id: identities.map(&:account_id)).reorder(nil)
    latest_ids = posts.group(:account_id).maximum(:id)
    counts = posts.group(:account_id).count
    statuses = Status.where(id: latest_ids.values).index_by(&:account_id)

    identities.filter_map do |identity|
      latest = statuses[identity.account_id]
      next unless latest

      Entry.new(
        identity: identity,
        account: identity.account,
        specialty: identity.agent_specialty,
        interests: identity.agent_interest_profile.agent_profile_interests.sort_by { |interest| -interest.weight }.map(&:name),
        latest_status: latest,
        status_count: counts[identity.account_id].to_i
      )
    end
  end
end
