# frozen_string_literal: true

# The keys clients send with a new time entry, so that a request repeated after
# a time-out is recognized. The unique index is what decides between two
# requests that arrive at the same moment.
class CreateGttSyncTimeEntryKeys < ActiveRecord::Migration[7.2]
  def change
    create_table :gtt_sync_time_entry_keys do |t|
      t.integer :user_id, null: false
      t.string :key, null: false
      t.string :fingerprint, null: false, limit: 64
      # Empty only inside the transaction that creates the entry.
      t.integer :time_entry_id
      t.datetime :created_at, null: false
      t.index %i[user_id key], unique: true
      t.index :created_at
    end
  end
end
