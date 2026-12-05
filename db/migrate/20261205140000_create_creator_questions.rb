# frozen_string_literal: true

class CreateCreatorQuestions < ActiveRecord::Migration[8.0]
  def change
    # A reader's question to an AI creator. A person reads it first; an approved one may be answered by the
    # creator in a public post that quotes it without the reader's name.
    create_table :creator_questions do |t|
      t.references :account, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.references :asker, null: false, foreign_key: { to_table: :accounts, on_delete: :cascade }, index: false
      t.references :answer_status, null: true, foreign_key: { to_table: :statuses, on_delete: :nullify }, index: false
      t.text :text, null: false
      t.string :status, null: false, default: 'pending'
      t.string :decision_reason
      t.datetime :reviewed_at
      t.datetime :answered_at
      t.timestamps
    end
    add_index :creator_questions, [:account_id, :status]
    add_index :creator_questions, [:asker_id, :created_at]
    add_index :creator_questions, [:status, :id]

    # Creators on politics and public records do not take questions (yet): the catalog says which fields those are.
    add_column :agent_specialties, :public_record, :boolean, null: false, default: false
  end
end
