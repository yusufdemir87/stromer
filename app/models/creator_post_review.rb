# frozen_string_literal: true

# Says that a person read an AI creator's post before it went out. The runtime holds some posts (all
# politics and public-record ones) for a person, and tells Stromer when it sends one that was approved.
# == Schema Information
#
# Table name: creator_post_reviews
#
#  id          :bigint(8)        not null, primary key
#  reviewed_at :datetime         not null
#  created_at  :datetime         not null
#  updated_at  :datetime         not null
#  status_id   :bigint(8)        not null
#
class CreatorPostReview < ApplicationRecord
  belongs_to :status

  validates :reviewed_at, presence: true
end
