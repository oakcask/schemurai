# frozen_string_literal: true

require_relative "../spec_helper"
require "fileutils"
require "tmpdir"
require_relative "../../oracle/lib/case_catalog"
require_relative "../../oracle/lib/runner"

RSpec.describe SchemuraiOracle::CaseCatalog do
  let(:repository_root) { Dir.mktmpdir }
  let(:catalog) { described_class.new(repository_root: repository_root) }
  let(:suite_path) { File.join(repository_root, "references/JSON-Schema-Test-Suite/validation/tests") }

  before do
    FileUtils.mkdir_p(File.join(repository_root, "oracle"))
    FileUtils.cp(File.expand_path("../../oracle/case_catalog.json", __dir__), File.join(repository_root, "oracle"))
  end

  after { FileUtils.remove_entry(repository_root) }

  def write_cases(path, groups)
    FileUtils.mkdir_p(suite_path)
    File.write(File.join(suite_path, path), JSON.generate("tests" => groups))
  end

  def test_group(description, schema: true, **metadata)
    {"description" => description, "schema" => schema, "tests" => [{"description" => "sample", "data" => "value", "valid" => true}]}
      .merge(metadata.transform_keys(&:to_s))
  end

  it "rejects a checkout without the required fixtures" do
    expect { catalog.each_case("draft7").to_a }.to raise_error(%r{no required official cases found under .*validation/tests})
  end

  it "filters shared fixtures by compatibility and preserves their original indexes", :aggregate_failures do
    write_cases("type.json", [test_group("all"), test_group("range", compatibility: "7,<=2019"), test_group("one", compatibility: "=2020")])

    expect(catalog.each_case("draft7").map(&:id)).to eq(%w[official:draft7:type.json:0:0 official:draft7:type.json:1:0])
    expect(catalog.each_case("draft2019-09").map(&:id)).to eq(%w[official:draft2019-09:type.json:0:0 official:draft2019-09:type.json:1:0])
    expect(catalog.each_case("draft2020-12").map(&:id)).to eq(%w[official:draft2020-12:type.json:0:0 official:draft2020-12:type.json:2:0])
  end

  it "isolates external schemas with the same retrieval URI", :aggregate_failures do # rubocop:disable RSpec/ExampleLength
    schema = {"$ref" => "urn:shared"}
    write_cases("ref.json", [
      test_group("first", schema: schema, externalSchemas: {"urn:shared" => {"type" => "string"}}),
      test_group("second", schema: schema, externalSchemas: {"urn:shared" => {"type" => "integer"}})
    ])
    runner = SchemuraiOracle::Runner.new(backend: :ruby, catalog: catalog)

    results = catalog.each_case("draft2020-12").map { |record| runner.run("catalog_case" => record.id, "operation" => "valid") }
    expect(results.map { |result| result.fetch("result").fetch("valid") }).to eq([true, false])
  end

  it "uses format tags to distinguish annotation from assertion" do
    schema = {"format" => "date"}
    annotation = test_group("annotation", schema: schema, tags: %w[format-annotation])
    assertion = test_group("assertion", schema: schema, tags: %w[format-assertion])
    write_cases("format-date.json", [annotation, assertion])

    expect(catalog.each_case("draft2020-12").map(&:options)).to eq([{}, {"format" => true}])
  end
end
