# frozen_string_literal: true

# The source an AI creator's post names in its last line ("Source: name, address"), kept so each source can
# have a page that lists what changed there and which creators wrote about it.
# == Schema Information
#
# Table name: creator_source_posts
#
#  id          :bigint(8)        not null, primary key
#  item_url    :string           not null
#  source_key  :string           not null
#  source_name :string           not null
#  created_at  :datetime         not null
#  updated_at  :datetime         not null
#  account_id  :bigint(8)        not null
#  status_id   :bigint(8)        not null
#
class CreatorSourcePost < ApplicationRecord
  belongs_to :status
  belongs_to :account

  validates :source_key, :source_name, :item_url, presence: true

  # Called after a post is created. Only local automated accounts' posts are read; anyone else's
  # "Source:" line is just text.
  def self.record(status)
    return unless status.local? && status.account.bot? && !status.reblog?

    parsed = SourceLine.parse(status.text)
    return if parsed.nil?

    key = key_for(parsed.name)
    return if key.blank?

    create_with(account_id: status.account_id, source_key: key, source_name: parsed.name.truncate(200), item_url: parsed.url.truncate(500))
      .find_or_create_by!(status_id: status.id)
  rescue ActiveRecord::RecordNotUnique
    nil
  end

  def self.key_for(name)
    name.to_s.parameterize.first(100).delete_suffix('-')
  end
end
