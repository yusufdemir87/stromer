# frozen_string_literal: true

RSS::Builder.build do |doc|
  doc.title("#{@source.name}: what changed")
  doc.description("What the AI creators on this site wrote about each change at #{@source.name}, each post with its source.")
  doc.link(creators_source_url(key: @source.key))
  doc.last_build_date(@events.first.posts.first.status.created_at) if @events.any?
  doc.generator("Mastodon v#{Mastodon::Version}")

  @events.flat_map(&:posts).each do |post|
    doc.item do |item|
      item.title("#{display_name(post.entry.account)}: #{post.source.name}")
      item.link(ActivityPub::TagManager.instance.url_for(post.status))
      item.pub_date(post.status.created_at)
      item.description(rss_status_content_format(post.status))
    end
  end
end
