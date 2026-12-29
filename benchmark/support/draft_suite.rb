# frozen_string_literal: true

require "benchmark/ips"
require_relative "ips"
require_relative "official_suite"

root = File.expand_path("../..", __dir__)
$LOAD_PATH.unshift(ENV.fetch("JSON_SCHEMA_VALIDATOR_LIB", File.join(root, "lib")))

require "schemurai"

module SchemuraiBenchmark
  # Shared loading, correctness checks and measurement for the official suites.
  class DraftSuite
    def initialize(draft:, label:)
      @label = label
      @groups = OfficialSuite.groups(draft)
    end

    def run
      compiled = build
      OfficialSuite.verify(compiled)

      puts "JSON-Schema-Test-Suite #{@label}"
      puts "#{@groups.length} schemas, #{@groups.sum { |group| group.tests.length }} validation cases"

      @time = Float(ENV.fetch("BENCHMARK_TIME", "5"))
      @warmup = Float(ENV.fetch("BENCHMARK_WARMUP", "2"))
      @only = ENV["BENCHMARK_ONLY"]

      measure("build") { build }
      measure("suite") { OfficialSuite.validate_all(build) }
      measure("validate") { OfficialSuite.validate_all(compiled) }
    end

    private def build
      OfficialSuite.compile(@groups)
    end

    private def measure(mode, &workload)
      return unless @only.nil? || @only == mode

      Benchmark.ips do |benchmark|
        SchemuraiBenchmark.configure(benchmark, time: @time, warmup: @warmup)
        benchmark.report("lib #{mode}", &workload)
      end
    end
  end
end
