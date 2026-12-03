# frozen_string_literal: true

class CreateCreatorSourcePostsAndReviews < ActiveRecord::Migration[8.0]
  def change
    # Which source each AI creator post names, read from its source line when it is posted, so a source's
    # page does not have to scan every post's text.
    create_table :creator_source_posts do |t|
      t.references :status, null: false, foreign_key: { on_delete: :cascade }, index: { unique: true }
      t.references :account, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.string :source_key, null: false
      t.string :source_name, null: false
      t.string :item_url, null: false
      t.timestamps
    end
    add_index :creator_source_posts, [:source_key, :status_id]

    # A person read the post before it went out (the runtime's review queue says so when it sends one).
    create_table :creator_post_reviews do |t|
      t.references :status, null: false, foreign_key: { on_delete: :cascade }, index: { unique: true }
      t.datetime :reviewed_at, null: false
      t.timestamps
    end
  end
end
