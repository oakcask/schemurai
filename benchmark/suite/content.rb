# frozen_string_literal: true

require "benchmark/ips"
require_relative "../support/official_suite"

root = File.expand_path("../..", __dir__)
$LOAD_PATH.unshift(ENV.fetch("JSON_SCHEMA_VALIDATOR_LIB", File.join(root, "lib")))

require "schemurai"

draft = ENV.fetch("BENCHMARK_DRAFT", "draft2020-12")
drafts = %w[draft7 draft2019-09 draft2020-12]
raise "BENCHMARK_DRAFT must be one of: #{drafts.join(", ")}" unless drafts.include?(draft)

suite = SchemuraiBenchmark::OfficialSuite
groups = suite.content_groups(draft)

compiled = suite.compile(groups)
suite.verify(compiled)

puts "JSON-Schema-Test-Suite #{draft} opt-in content assertions"
puts "#{groups.length} schemas, #{groups.sum { |group| group.tests.length }} validation cases"

time = Float(ENV.fetch("BENCHMARK_TIME", "5"))
warmup = Float(ENV.fetch("BENCHMARK_WARMUP", "2"))
only = ENV["BENCHMARK_ONLY"]

Benchmark.ips do |benchmark|
  benchmark.config(time: time, warmup: warmup)
  benchmark.report("lib build") { suite.compile(groups) } if only.nil? || only == "build"
  benchmark.report("lib suite") { suite.validate_all(suite.compile(groups)) } if only.nil? || only == "suite"
  benchmark.report("lib validate") { suite.validate_all(compiled) } if only.nil? || only == "validate"
end
