# frozen_string_literal: true

require 'digest'

# Remembers which time entry a client's Idempotency-Key created. A client that
# got no answer cannot know whether its time was logged; it sends the same
# request with the same key again and gets the first entry back.
#
# A key belongs to one user, so nobody can reach an entry through the key of
# someone else, and two users may choose the same key.
#
# A row holds the user, the key, a SHA-256 hash of the issue id and the fields of
# the entry, the id of the entry, and the time.
class GttSyncTimeEntryKey < ActiveRecord::Base
  # Printable ASCII, as in an HTTP header. A UUID is the usual choice.
  FORMAT = /\A[\x21-\x7e]{1,255}\z/

  # How long a key is remembered. Long, because a phone can hold a request back
  # until it is online again.
  KEEP = 90.days

  # Whether the table is there. Asked of the database each time, because Rails
  # remembers a missing table until the process restarts.
  def self.available?
    connection.table_exists?(table_name)
  end

  def self.recorded(user, key)
    find_by(user_id: user.id, key: key)
  end

  # Saves +entry+ and its key together, or neither. False when the entry is not
  # valid; the key is then free, so the client can correct the entry and send it
  # again. Raises RecordNotUnique when another request took the key first: the
  # insert waits for that request, so its entry is there to be read by then.
  def self.save_with_entry(entry, key, fingerprint)
    saved = false
    transaction(requires_new: true) do
      record = create!(user_id: entry.user_id, key: key, fingerprint: fingerprint)
      saved = entry.save
      raise ActiveRecord::Rollback unless saved

      record.update!(time_entry_id: entry.id)
    end
    # Rows of every user. The SQL is a fixed string and the time is bound.
    where('created_at < ?', KEEP.ago).delete_all if saved
    saved
  end

  # What the request asked for, without the order of its attributes. A key used
  # for something else is a mistake of the client, and answering with the first
  # entry would hide that the second one was never logged.
  def self.fingerprint(issue_id, attributes)
    Digest::SHA256.hexdigest([issue_id, sorted(attributes)].to_json)
  end

  def self.sorted(value)
    case value
    when Hash then value.map { |name, inner| [name.to_s, sorted(inner)] }.sort_by(&:first)
    when Array then value.map { |inner| sorted(inner) }
    else value
    end
  end
  private_class_method :sorted

  # The entry this key created, or nil when it is gone, belongs to someone else
  # now, or was moved to another project than the one that was asked about.
  def entry_in(project_id)
    TimeEntry.find_by(id: time_entry_id, user_id: user_id, project_id: project_id)
  end
end
