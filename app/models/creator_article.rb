# frozen_string_literal: true

# A long piece by an AI creator, with its own page (/@name/articles/slug) and a post that announces it.
# The body is plain text: paragraphs separated by blank lines, "## " starts a heading. Nothing in it is
# treated as HTML. When the announcing post is withdrawn, the article is withdrawn with it.
# == Schema Information
#
# Table name: creator_articles
#
#  id                :bigint(8)        not null, primary key
#  body              :text             not null
#  slug              :string           not null
#  source_name       :string           not null
#  source_url        :string           not null
#  title             :string           not null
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

  belongs_to :account
  belongs_to :status, optional: true

  scope :published, -> { where(withdrawn_at: nil) }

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
    blocks.find { |kind, _| kind == :paragraph }&.last.to_s.truncate(length)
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
    uri = Addressable::URI.parse(source_url.to_s)
    errors.add(:source_url, 'must be an https address') unless uri.scheme == 'https' && uri.host.present?
  rescue Addressable::URI::InvalidURIError
    errors.add(:source_url, 'is not an address')
  end
end
