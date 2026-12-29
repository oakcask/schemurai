# frozen_string_literal: true

require "benchmark/ips"
require "json"
require_relative "../fixtures/large_errors"
require_relative "../support/official_suite"

root = File.expand_path("../..", __dir__)
$LOAD_PATH.unshift(ENV.fetch("JSON_SCHEMA_VALIDATOR_LIB", File.join(root, "lib")))

require "schemurai"

suite = SchemuraiBenchmark::OfficialSuite
official_groups = suite.groups("draft2020-12")

width = Integer(ENV.fetch("BENCHMARK_WIDTH", "1000"))
raise "BENCHMARK_WIDTH must be positive" unless width.positive?

large_groups = LargeErrorFixtures.groups(width: width)

def allocations(iterations)
  GC.start
  before = GC.stat(:total_allocated_objects)
  iterations.times { yield }
  (GC.stat(:total_allocated_objects) - before).fdiv(iterations)
end

official = suite.compile(official_groups)
registry = Schemurai::SchemaRegistry.new
large = large_groups.map { |group| [registry.compile(group.fetch("schema")), group.fetch("tests")] }
suite.verify(official, detailed: true)
suite.verify(large, detailed: true)

workloads = {
  "official validate" => -> { suite.validate_all(official, detailed: true) },
  "large valid?" => -> { suite.validate_all(large, detailed: false) },
  "large validate" => -> { suite.validate_all(large, detailed: true) }
}

allocation_iterations = Integer(ENV.fetch("BENCHMARK_ITERATIONS", "100"))
raise "BENCHMARK_ITERATIONS must be positive" unless allocation_iterations.positive?

puts "Detailed error validation"
puts "#{official_groups.length} official schemas, #{official_groups.sum { |group| group.tests.length }} cases"
puts "#{large_groups.length} large schemas, #{large_groups.sum { |group| group.fetch("tests").length }} cases, width #{width}"
puts "Allocated objects per workload (#{allocation_iterations} iterations)"
workloads.each do |name, workload|
  puts "%17s %10.1f" % [name, allocations(allocation_iterations, &workload)]
end

time = Float(ENV.fetch("BENCHMARK_TIME", "5"))
warmup = Float(ENV.fetch("BENCHMARK_WARMUP", "2"))

Benchmark.ips do |benchmark|
  benchmark.config(time: time, warmup: warmup)
  workloads.each { |name, workload| benchmark.report(name, &workload) }
end
