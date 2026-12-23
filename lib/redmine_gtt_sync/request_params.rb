# frozen_string_literal: true

module RedmineGttSync
  # Shape checks for request input, so a malformed request is a 400 with a
  # readable message and never reaches a cast or a query that raises (a 500).
  #
  # These checks decide only whether a value can be read at all. Whether it is
  # allowed or valid stays with Redmine: safe_attributes, model validation and
  # the visibility scopes.
  module RequestParams
    # The dates and times this contract accepts. PostgreSQL rejects years far
    # outside this range with an error instead of an empty result.
    YEARS = (1..9999)

    # Time-entry attributes that hold one value each.
    TIME_ENTRY_SCALARS = %w[hours activity_id spent_on comments].freeze

    module_function

    # One value: text, a number, a boolean, or nothing. Not a list or an object
    # (?from[]=... arrives as an Array, ?from[a]=... as Parameters), and no NUL
    # character, which PostgreSQL cannot store or compare.
    def scalar?(value)
      case value
      when nil, true, false, Numeric then true
      when String then value.exclude?("\0")
      else false
      end
    end

    # A positive database id written in plain digits. Integer() alone would
    # read "010" as octal 8 and accept "0x10" and "1_0".
    def id(raw)
      text = raw.to_s.strip
      text.match?(/\A\d+\z/) && text.to_i.positive? ? text.to_i : nil
    end

    # What is wrong with a time-entry payload, or nil when Redmine can read it.
    # Only the shape is checked; a missing or refused value is a validation
    # message from Redmine (422).
    def time_entry_error(attributes)
      return 'time_entry must be an object' unless attributes.is_a?(ActionController::Parameters)

      bad = TIME_ENTRY_SCALARS.find { |name| !scalar?(attributes[name]) }
      return "#{bad} must be one plain value" if bad
      return 'hours must be a finite number' unless finite?(attributes[:hours])
      return 'spent_on must be a date (YYYY-MM-DD)' unless storable_date?(attributes[:spent_on])

      custom_fields_error(attributes)
    end

    # Redmine reads custom values in two forms: custom_fields, a list of
    # {id, value} objects, and custom_field_values, an object keyed by id.
    def custom_fields_error(attributes)
      list = attributes[:custom_fields]
      unless list.blank? || (list.is_a?(Array) && list.all?(ActionController::Parameters))
        return 'custom_fields must be a list of objects with id and value'
      end

      map = attributes[:custom_field_values]
      unless map.blank? || map.is_a?(ActionController::Parameters)
        return 'custom_field_values must be an object keyed by custom field id'
      end

      values = Array(list).map { |item| item[:value] } + (map.presence&.values || [])
      'a custom field value must be text or a list of texts' unless values.all? { |v| custom_value?(v) }
    end

    def custom_value?(value)
      value.is_a?(Array) ? value.all? { |item| scalar?(item) } : scalar?(value)
    end

    # Text such as "1:30" or "abc" is Redmine's to parse or refuse; only a
    # number too large for a float has to be stopped here.
    def finite?(value)
      number = value.is_a?(String) ? Float(value, exception: false) : value
      !number.is_a?(Float) || number.finite?
    end

    # Text that is no date at all passes: Redmine answers that with its own
    # validation message.
    def storable_date?(value)
      return true if value.blank?

      YEARS.cover?(Date.parse(value.to_s).year)
    rescue Date::Error
      true
    end
  end
end
