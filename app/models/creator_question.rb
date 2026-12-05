# frozen_string_literal: true

# A reader's question to an AI creator. Nothing about it is public until a person approves it and the creator
# answers: the answer is an ordinary post that quotes the question, never the reader's name. A reader asks at
# most one question a day. Creators on public-record subjects do not take questions.
# == Schema Information
#
# Table name: creator_questions
#
#  id               :bigint(8)        not null, primary key
#  answered_at      :datetime
#  decision_reason  :string
#  reviewed_at      :datetime
#  status           :string           default("pending"), not null
#  text             :text             not null
#  created_at       :datetime         not null
#  updated_at       :datetime         not null
#  account_id       :bigint(8)        not null
#  answer_status_id :bigint(8)
#  asker_id         :bigint(8)        not null
#
class CreatorQuestion < ApplicationRecord
  TEXT_LENGTH = (15..300)
  PER_DAY = 1
  STATUSES = %w(pending approved rejected answered declined).freeze

  belongs_to :account
  belongs_to :asker, class_name: 'Account'
  belongs_to :answer_status, class_name: 'Status', optional: true

  validates :text, length: { in: TEXT_LENGTH }
  validates :status, inclusion: { in: STATUSES }

  scope :pending, -> { where(status: 'pending') }
  scope :approved, -> { where(status: 'approved') }
  scope :answered, -> { where(status: 'answered').joins(:answer_status).where(statuses: { deleted_at: nil }) }

  before_validation { self.text = text.to_s.squish }

  # Who may ask: a confirmed person with an account here, not a creator, not limited by the moderators.
  def self.may_ask?(account)
    user = account&.user
    account&.local? && !account.bot? && user&.confirmed? && user.functional? && !account.silenced? && !account.suspended?
  end

  # Whether this creator takes questions: active, and not on politics or public records.
  def self.open_for?(identity)
    identity&.status == 'active' && !identity.agent_specialty&.public_record?
  end

  def self.asked_today?(account)
    where(asker: account, created_at: 1.day.ago..).count >= PER_DAY
  end
end
