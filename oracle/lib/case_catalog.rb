# frozen_string_literal: true

require "json"

module SchemuraiOracle
  CaseRecord = Data.define(
    :id, :dialect, :feature, :classification, :description, :schema, :schemas,
    :instance, :expected, :options
  )

  CaseGroup = Data.define(:path, :index, :feature, :classification, :description, :schema, :schemas, :tests, :options) do
    def compile_options
      {schemas: schemas, **options.transform_keys(&:to_sym)}
    end
  end

  class CaseCatalog
    CLASSIFICATIONS = %w[selected skipped pending].freeze
    DIALECTS = {
      "draft7" => [7, "http://json-schema.org/draft-07/schema#"],
      "draft2019-09" => [2019, "https://json-schema.org/draft/2019-09/schema"],
      "draft2020-12" => [2020, "https://json-schema.org/draft/2020-12/schema"]
    }.freeze

    attr_reader :configuration, :repository_root

    def initialize(repository_root: File.expand_path("../..", __dir__))
      @repository_root = repository_root
      @configuration = JSON.parse(File.read(File.join(repository_root, "oracle/case_catalog.json")))
    end

    def each_group(dialect, paths: nil)
      return enum_for(__method__, dialect, paths: paths) unless block_given?

      release, uri = DIALECTS.fetch(dialect)
      settings = configuration.fetch("dialects").fetch(dialect)
      suite_files.each do |path, groups|
        next if paths && !paths.include?(path)

        groups.each_with_index do |group, index|
          next unless compatible?(group["compatibility"], release)

          options, feature, classification = classify(path, group, settings)
          yield CaseGroup.new(
            path: path, index: index, feature: feature, classification: classification,
            description: "#{path}: #{group.fetch("description")}",
            schema: with_dialect(group.fetch("schema"), uri),
            schemas: group.fetch("externalSchemas", {}).transform_values { |schema| with_dialect(schema, uri) },
            tests: group.fetch("tests"), options: options
          )
        end
      end
    end

    def each_case(dialect = nil)
      return enum_for(__method__, dialect) unless block_given?

      (dialect ? [dialect] : configuration.fetch("dialects").keys).each do |name|
        each_group(name).each do |group|
          group.tests.each_with_index do |test, index|
            yield CaseRecord.new(
              id: "official:#{name}:#{group.path}:#{group.index}:#{index}",
              dialect: name, feature: group.feature, classification: group.classification,
              description: "#{group.description} / #{test.fetch("description")}",
              schema: group.schema, schemas: group.schemas, instance: test.fetch("data"),
              expected: test.fetch("valid"), options: group.options
            )
          end
        end
      end
    end

    def fetch(case_id)
      @case_index ||= each_case.to_h { |record| [record.id, record] }
      @case_index.fetch(case_id) { raise KeyError, "unknown oracle case #{case_id.inspect}" }
    end

    def counts(dialect = nil)
      initial = CLASSIFICATIONS.to_h { |classification| [classification, 0] }
      each_case(dialect).each_with_object(initial) { |record, result| result[record.classification] += 1 }
    end

    private def suite_files
      @suite_files ||= begin
        relative_root = File.join(configuration.fetch("suite_root"), "validation", "tests")
        root = File.join(repository_root, relative_root)
        required = Dir.glob("*.json", base: root).sort
        raise "no required official cases found under #{relative_root}" if required.empty?

        optional = Dir.glob("optional/*.json", base: root).sort
        (required + optional).to_h do |path|
          [path, JSON.parse(File.read(File.join(root, path))).fetch("tests")]
        end
      end
    end

    private def compatible?(compatibility, release)
      compatible = true
      compatibility.to_s.split(",").each do |constraint|
        match = /\A(<=|=)?(\d+)\z/.match(constraint)
        raise ArgumentError, "invalid official suite compatibility #{compatibility.inspect}" unless match

        operator, version = match.captures
        version = Integer(version, 10)
        compatible = case operator
        when "<=" then release <= version
        when "=" then release == version
        else release >= version
        end
        break if release <= version
      end
      compatible
    end

    private def with_dialect(schema, uri)
      return schema unless schema.is_a?(Hash) && !schema.key?("$schema")

      schema.merge("$schema" => uri)
    end

    private def classify(path, group, settings)
      tags = group.fetch("tags", [])
      format = File.basename(path, ".json").delete_prefix("format-")
      pending = configuration.fetch("pending_optional_cases", {}).fetch(path, [])
      if pending.include?(group.fetch("description")) || (tags - %w[format-assertion format-annotation]).any?
        [{}, "optional", "pending"]
      elsif tags.include?("format-assertion")
        selected = settings.fetch("enabled_formats").include?(format)
        [{"format" => true}, "format", selected ? "selected" : "pending"]
      elsif path == "optional/content.json"
        [{"content" => true}, "content", "selected"]
      else
        [{}, path.start_with?("optional/") ? "optional" : "core", "selected"]
      end
    end
  end
end
