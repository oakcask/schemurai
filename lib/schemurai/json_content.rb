# frozen_string_literal: true

require "json"

module Schemurai
  module Internal
    module JsonContent
      module_function def parse(source)
        value = JSON.parse(source)
        bytes = source.encoding.ascii_compatible? ? source : source.encode(Encoding::UTF_8)
        raise JSON::ParserError, "unpaired low surrogate" if unpaired_low_surrogate?(bytes)

        value
      end

      module_function def unpaired_low_surrogate?(source)
        at = 0
        preceding_high = false
        while at < source.bytesize
          if source.getbyte(at) == 92
            start = at
            at += 1 while at < source.bytesize && source.getbyte(at) == 92
            slashes = at - start
            if slashes.odd? && source.getbyte(at) == 117
              digits = source.byteslice(at + 1, 4)
              if digits && /\A[0-9a-fA-F]{4}\z/.match?(digits)
                code = digits.to_i(16)
                return true if (0xDC00..0xDFFF).cover?(code) && !(preceding_high && slashes == 1)

                preceding_high = (0xD800..0xDBFF).cover?(code)
                at += 5
                next
              end
            end
          else
            at += 1
          end
          preceding_high = false
        end
        false
      end
    end
  end
end
