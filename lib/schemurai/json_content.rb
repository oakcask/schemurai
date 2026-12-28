# frozen_string_literal: true

require "json"

module Schemurai
  module Internal
    module JsonContent
      module_function def parse(source)
        value = JSON.parse(source)
        pending = [value]
        until pending.empty?
          case (node = pending.pop)
          when String
            raise JSON::ParserError, "invalid Unicode in JSON string" unless node.valid_encoding?
          when Array
            pending.concat(node)
          when Hash
            node.each { |key, item| pending.push(key, item) }
          end
        end
        value
      end
    end
  end
end
