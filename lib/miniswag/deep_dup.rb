# frozen_string_literal: true

module Miniswag
  # Recursive Hash/Array copy; leaves that can't be duped (Proc, IO) are kept as-is.
  module DeepDup
    def self.call(obj)
      case obj
      when Hash
        obj.each_with_object({}) { |(k, v), h| h[k] = DeepDup.call(v) }
      when Array
        obj.map { |v| DeepDup.call(v) }
      else
        begin
          obj.dup
        rescue TypeError
          obj
        end
      end
    end
  end
end