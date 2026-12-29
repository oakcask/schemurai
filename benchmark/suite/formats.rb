# frozen_string_literal: true

require "benchmark/ips"
require_relative "../support/official_suite"

root = File.expand_path("../..", __dir__)
$LOAD_PATH.unshift(ENV.fetch("JSON_SCHEMA_VALIDATOR_LIB", File.join(root, "lib")))

require "schemurai"

suite = SchemuraiBenchmark::OfficialSuite
groups_by_format = suite.groups("draft2020-12")
  .select { |group| group.feature == "format" && !group.path.start_with?("optional/") }
  .group_by { |group| File.basename(group.path, ".json").delete_prefix("format-") }
formats = groups_by_format.keys
selected_format = ENV["BENCHMARK_FORMAT"]
if selected_format
  raise "BENCHMARK_FORMAT must be one of: #{formats.join(", ")}" unless formats.include?(selected_format)

  formats = [selected_format]
end
groups = groups_by_format.values_at(*formats).flatten

compiled_by_format = groups_by_format.slice(*formats).transform_values { |format_groups| suite.compile(format_groups) }
compiled_by_format.each_value { |compiled| suite.verify(compiled) }

puts "JSON-Schema-Test-Suite Draft 2020-12 supported formats"
puts "#{groups.length} schemas, #{groups.sum { |group| group.tests.length }} validation cases"
formats.each do |format|
  format_groups = groups_by_format.fetch(format)
  format_cases = format_groups.sum { |group| group.tests.length }
  puts "  #{format}: #{format_cases} cases"
end

time = Float(ENV.fetch("BENCHMARK_TIME", "5"))
warmup = Float(ENV.fetch("BENCHMARK_WARMUP", "2"))
only = ENV["BENCHMARK_ONLY"]

if only.nil? || only == "build"
  formats.each do |format|
    Benchmark.ips do |benchmark|
      benchmark.config(time: time, warmup: warmup)
      benchmark.report("lib #{format} build") { suite.compile(groups_by_format.fetch(format)) }
    end
  end
end

if only.nil? || only == "suite"
  formats.each do |format|
    Benchmark.ips do |benchmark|
      benchmark.config(time: time, warmup: warmup)
      benchmark.report("lib #{format} suite") do
        suite.validate_all(suite.compile(groups_by_format.fetch(format)))
      end
    end
  end
end

if only.nil? || only == "validate"
  formats.each do |format|
    Benchmark.ips do |benchmark|
      benchmark.config(time: time, warmup: warmup)
      benchmark.report("lib #{format} validate") { suite.validate_all(compiled_by_format.fetch(format)) }
    end
  end
end
