# frozen_string_literal: true

require "base64"
require_relative "../../oracle/lib/case_catalog"

module SchemuraiBenchmark
  module OfficialSuite
    module_function def groups(draft, paths: nil)
      SchemuraiOracle::CaseCatalog.new.each_group(draft, paths: paths)
        .select { |group| group.classification == "selected" }
    end

    module_function def content_groups(draft)
      selected = groups(draft, paths: %w[content.json optional/content.json])
      raise "content tests unavailable for #{draft}" if selected.empty?

      selected.map do |group|
        tests = group.tests.map do |test|
          test.merge("valid" => valid_content?(group.schema, test.fetch("data")))
        end
        group.with(tests: tests, options: group.options.merge("content" => true))
      end
    end

    module_function def valid_content?(schema, data)
      return true unless data.is_a?(String)

      decoded = (schema["contentEncoding"] == "base64") ? Base64.strict_decode64(data) : data
      JSON.parse(decoded) if schema["contentMediaType"] == "application/json"
      true
    rescue ArgumentError, JSON::ParserError
      false
    end
    private_class_method :valid_content?

    module_function def compile(groups)
      groups.map do |group|
        [Schemurai.compile(group.schema, **group.compile_options), group.tests]
      end
    end

    module_function def validate_all(compiled, detailed: false)
      compiled.each do |validator, tests|
        tests.each do |test|
          detailed ? validator.validate(test.fetch("data")) : validator.valid?(test.fetch("data"))
        end
      end
    end

    module_function def verify(compiled, detailed: false)
      wrong = compiled.sum do |validator, tests|
        tests.count do |test|
          data = test.fetch("data")
          valid = detailed ? validator.validate(data).valid? : validator.valid?(data)
          valid != test.fetch("valid")
        end
      end
      raise "validator produced #{wrong} wrong results" unless wrong.zero?
    end
  end
end
