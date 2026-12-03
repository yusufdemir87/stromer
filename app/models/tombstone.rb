# frozen_string_literal: true

# == Schema Information
#
# Table name: tombstones
#
#  id                :bigint(8)        not null, primary key
#  by_moderator      :boolean
#  uri               :string           not null
#  withdrawal_reason :string
#  created_at        :datetime         not null
#  updated_at        :datetime         not null
#  account_id        :bigint(8)        not null
#

class Tombstone < ApplicationRecord
  belongs_to :account

  # Readers told that a bookmarked post was withdrawn (Stromer).
  has_many :notifications, as: :activity, dependent: :delete_all, inverse_of: false

  validates :uri, presence: true
end
