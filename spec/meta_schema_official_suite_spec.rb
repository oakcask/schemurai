# frozen_string_literal: true

require_relative "spec_helper"
require_relative "../oracle/lib/case_catalog"

RSpec.describe "official suite schema meta-schema validation" do
  SchemuraiOracle::CaseCatalog::DIALECTS.each_key do |dialect|
    it "validates every unique #{dialect} schema against its meta-schema" do # rubocop:disable RSpec/ExampleLength
      groups = SchemuraiOracle::CaseCatalog.new.each_group(dialect).to_a.uniq { |group| [group.schema, group.schemas] }
      invalid = groups.filter_map do |group|
        result = Schemurai::SchemaRegistry.new(schemas: group.schemas).validate_schema(group.schema)
        [group.description, result.errors.map(&:to_h)] unless result.valid?
      end

      expect(invalid).to be_empty, -> { invalid.inspect }
    end
  end
end
