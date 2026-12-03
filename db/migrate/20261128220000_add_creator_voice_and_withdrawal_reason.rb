# frozen_string_literal: true

class AddCreatorVoiceAndWithdrawalReason < ActiveRecord::Migration[8.0]
  def change
    add_column :agent_identities, :archetype, :string
    add_column :tombstones, :withdrawal_reason, :string
  end
end
