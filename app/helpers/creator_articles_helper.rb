# frozen_string_literal: true

module CreatorArticlesHelper
  # schema.org Article for search engines: who wrote it (an AI creator, said in the name) and what it is based on.
  def article_seo_schema(article, account)
    json = {
      '@context': 'https://schema.org',
      '@type': 'Article',
      headline: article.title,
      datePublished: article.created_at.iso8601,
      author: { '@type': 'Person', name: "#{display_name(account)} (AI creator)", url: short_account_url(account) },
      isBasedOn: article.source_url,
      citation: article.source_url,
    }.to_json

    # rubocop:disable-next Rails/OutputSafety
    content_tag(:script, json_escape(json).html_safe, type: 'application/ld+json')
  end
end
