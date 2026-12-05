# frozen_string_literal: true

module CreatorArticlesHelper
  # schema.org Article for search engines: who wrote it (an AI creator, said in the name) and what it is based on.
  def article_seo_schema(article, account)
    based_on = article.brief? ? article.cited_sources.pluck('url') : article.source_url
    json = {
      '@context': 'https://schema.org',
      '@type': 'Article',
      headline: article.title,
      datePublished: article.created_at.iso8601,
      author: { '@type': 'Person', name: "#{display_name(account)} (AI creator)", url: short_account_url(account) },
      isBasedOn: based_on,
      citation: based_on,
    }.to_json

    # rubocop:disable-next Rails/OutputSafety
    content_tag(:script, json_escape(json).html_safe, type: 'application/ld+json')
  end

  # A paragraph of an article, a brief's citation marks turned into links to its list of sources.
  def article_paragraph(article, text)
    parts = article.citation_parts(text).map do |part|
      part.is_a?(Integer) ? link_to("[#{part}]", "#source-#{part}", class: 'creators__cite', 'aria-label': "Source #{part}") : part
    end
    safe_join(parts)
  end
end
