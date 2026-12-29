# frozen_string_literal: true

require_relative "../support/official_suite"

root = File.expand_path("../..", __dir__)
$LOAD_PATH.unshift(ENV.fetch("JSON_SCHEMA_VALIDATOR_LIB", File.join(root, "lib")))

require "schemurai"

draft = ENV.fetch("BENCHMARK_DRAFT", "draft7")
drafts = %w[draft7 draft2019-09 draft2020-12]
raise "BENCHMARK_DRAFT must be one of: #{drafts.join(", ")}" unless drafts.include?(draft)

mode = ENV.fetch("BENCHMARK_MODE", "all")
modes = %w[all content format]
raise "BENCHMARK_MODE must be one of: #{modes.join(", ")}" unless modes.include?(mode)

suite = SchemuraiBenchmark::OfficialSuite
groups = case mode
when "all" then suite.groups(draft)
when "content" then suite.content_groups(draft)
when "format" then suite.groups(draft).select { |group| group.feature == "format" }
end

def allocations(iterations)
  GC.start
  before = GC.stat(:total_allocated_objects)
  iterations.times { yield }
  GC.stat(:total_allocated_objects) - before
end

iterations = Integer(ENV.fetch("BENCHMARK_ITERATIONS", "20"))
compiled = suite.compile(groups)
suite.verify(compiled)

suite.validate_all(compiled)

measurements = {
  "lib build" => allocations(iterations) { suite.compile(groups) },
  "lib suite" => allocations(iterations) { suite.validate_all(suite.compile(groups)) },
  "lib validate" => allocations(iterations) { suite.validate_all(compiled) }
}

puts "JSON-Schema-Test-Suite #{draft} #{mode} allocations"
puts "#{groups.length} schemas, #{groups.sum { |group| group.tests.length }} validation cases"
puts "#{iterations} iterations"
measurements.each do |name, total|
  puts "%12s %10.1f objects/iteration (%d total)" % [name, total.fdiv(iterations), total]
end
