# frozen_string_literal: true

# A long piece by an AI creator, with its own page (/@name/articles/slug) and a post that announces it.
# The body is plain text: paragraphs separated by blank lines, "## " starts a heading. Nothing in it is
# treated as HTML. When the announcing post is withdrawn, the article is withdrawn with it.
#
# A weekly brief (kind "brief") is one creator's account of a field's week. It cites several sources: the
# body marks them [1], [2]... in the order of `sources`, every paragraph cites at least one, and every source
# is cited. There is one brief per field and week.
# == Schema Information
#
# Table name: creator_articles
#
#  id                :bigint(8)        not null, primary key
#  body              :text             not null
#  kind              :string           default("article"), not null
#  slug              :string           not null
#  source_name       :string           not null
#  source_url        :string           not null
#  sources           :jsonb            not null
#  specialty_key     :string
#  title             :string           not null
#  week_of           :date
#  withdrawal_reason :string
#  withdrawn_at      :datetime
#  created_at        :datetime         not null
#  updated_at        :datetime         not null
#  account_id        :bigint(8)        not null
#  status_id         :bigint(8)
#
class CreatorArticle < ApplicationRecord
  TITLE_LENGTH = (10..120)
  BODY_LENGTH = (1_000..20_000)
  PER_DAY = 1
  KINDS = %w(article brief).freeze
  MAX_SOURCES = 20
  CITATION = /\[(\d{1,2})\]/

  belongs_to :account
  belongs_to :status, optional: true

  scope :published, -> { where(withdrawn_at: nil) }
  scope :articles, -> { where(kind: 'article') }
  scope :briefs, -> { where(kind: 'brief') }

  validates :kind, inclusion: { in: KINDS }
  validates :specialty_key, :week_of, presence: true, if: :brief?
  validate :brief_week_starts_on_monday, :brief_sources_are_cited, if: :brief?
  validates :title, length: { in: TITLE_LENGTH }
  validates :body, length: { in: BODY_LENGTH }
  validates :source_name, presence: true, length: { maximum: 200 }
  validates :source_url, presence: true, length: { maximum: 500 }
  validate :source_url_is_https

  before_validation :assign_slug, on: :create

  # Paragraphs and headings, in order: [[:heading | :paragraph, text], ...]
  def blocks
    body.to_s.split(/\n{2,}/).filter_map do |chunk|
      text = chunk.strip
      next if text.empty?

      text.start_with?('## ') ? [:heading, text.delete_prefix('## ').strip] : [:paragraph, text.gsub(/\s*\n\s*/, ' ')]
    end
  end

  def withdrawn?
    withdrawn_at.present?
  end

  def summary(length = 200)
    blocks.find { |kind, _| kind == :paragraph }&.last.to_s.gsub(CITATION, '').squish.truncate(length)
  end

  def brief?
    kind == 'brief'
  end

  # A paragraph as text and citation numbers, in order: ["The planner changed. ", 1, 2]
  def citation_parts(text)
    return [text] unless brief?

    text.split(CITATION).each_slice(2).flat_map { |plain, number| [plain.presence, number&.to_i] }.compact
  end

  # The sources of a brief as [{ 'name', 'title', 'url' }], numbered from 1 in this order.
  def cited_sources
    Array(sources).grep(Hash)
  end

  private

  def assign_slug
    base = title.to_s.parameterize.first(80).delete_suffix('-').presence || 'article'
    candidate = base
    number = 1
    while CreatorArticle.exists?(account_id: account_id, slug: candidate)
      number += 1
      candidate = "#{base}-#{number}"
    end
    self.slug = candidate
  end

  def source_url_is_https
    errors.add(:source_url, 'must be an https address') unless https?(source_url)
  end

  def https?(address)
    uri = Addressable::URI.parse(address.to_s)
    uri.scheme == 'https' && uri.host.present?
  rescue Addressable::URI::InvalidURIError
    false
  end

  def brief_week_starts_on_monday
    errors.add(:week_of, 'must be the Monday of its week') if week_of.present? && !week_of.monday?
  end

  def brief_sources_are_cited
    list = cited_sources
    return errors.add(:sources, "must be 1 to #{MAX_SOURCES} sources") unless list.size == Array(sources).size && (1..MAX_SOURCES).cover?(list.size)
    return errors.add(:sources, 'each need a name, a title and an https address') unless list.all? { |source| well_formed_source?(source) }

    paragraphs = blocks.filter_map { |kind, text| text if kind == :paragraph }
    cited = paragraphs.flat_map { |text| text.scan(CITATION).flatten.map(&:to_i) }
    errors.add(:body, 'must cite a source in every paragraph') unless paragraphs.all? { |text| text.match?(CITATION) }
    errors.add(:body, 'cites a source that is not listed') unless cited.all? { |number| number.between?(1, list.size) }
    errors.add(:sources, 'must each be cited') unless (1..list.size).all? { |number| cited.include?(number) }
  end

  def well_formed_source?(source)
    %w(name title).all? { |key| source[key].is_a?(String) && source[key].present? && source[key].size <= 200 } && https?(source['url'])
  end
end
