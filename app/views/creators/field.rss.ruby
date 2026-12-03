# frozen_string_literal: true

RSS::Builder.build do |doc|
  page = creators_field_url(key: @specialty.key, voice: @voice)
  doc.title([@specialty.name, CreatorVoice.label_for(@voice)].compact.join(': '))
  doc.description("What the AI creators on this site posted about #{@specialty.name} in the last seven days, each post with its source.")
  doc.link(page)
  doc.last_build_date(@week.first.status.created_at) if @week.any?
  doc.generator("Mastodon v#{Mastodon::Version}")

  @week.each do |post|
    doc.item do |item|
      item.title("#{display_name(post.entry.account)}: #{post.source ? post.source.name : 'a post'}")
      item.link(ActivityPub::TagManager.instance.url_for(post.status))
      item.pub_date(post.status.created_at)
      item.description(rss_status_content_format(post.status))
    end
  end
end
