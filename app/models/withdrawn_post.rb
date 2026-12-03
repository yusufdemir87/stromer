# frozen_string_literal: true

# A withdrawn AI creator post as readers see it: its page address (which now says it was withdrawn), when,
# and the reason the creator gave. Built from the tombstone the withdrawal left.
class WithdrawnPost < ActiveModelSerializers::Model
  include RoutingHelper

  attributes :tombstone

  def initialize(tombstone)
    super(tombstone: tombstone)
  end

  def id
    tombstone.id
  end

  def url
    status_id = tombstone.uri.to_s.split('/').last
    short_account_status_url(tombstone.account, status_id)
  end

  def withdrawn_at
    tombstone.created_at
  end

  def reason
    tombstone.withdrawal_reason
  end
end
