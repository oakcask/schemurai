# frozen_string_literal: true

require "json"
require "objspace"
require_relative "../../support/measurement"
require_relative "../../../lib/schemurai"

abort "Run Ruby with --yjit" unless RubyVM::YJIT.enabled?
width = Integer(ENV.fetch("BENCHMARK_WIDTH", "1000"))
iterations = Integer(ENV.fetch("BENCHMARK_ITERATIONS", "31"))
batch = Integer(ENV.fetch("BENCHMARK_BATCH", "100"))
abort "benchmark settings must be positive" unless [width, iterations, batch].all?(&:positive?)
schema = {"items" => {"type" => "string", "pattern" => "needle"}}
validators = %i[native vm].to_h { |backend| [backend, Schemurai.compile(schema, backend: backend)] }
coderange = ->(value) { JSON.parse(ObjectSpace.dump(value)).fetch("coderange", "unavailable") }
results = {}
%w[constructed parsed verified].product([true, false]).each do |source, expected|
  %i[valid? validate].each do |method|
    values = Array.new(width) { "日" * 1365 + "needle" }
    values[-1] = "日" * 1365 + "needl" unless expected
    values = JSON.parse(JSON.generate(values)) unless source == "constructed"
    values.each(&:valid_encoding?) if source == "verified"
    before = coderange.call(values.first)
    native = validators.fetch(:native)
    program = native.instance_variable_get(:@evaluator).instance_variable_get(:@program)
    abort "unsupported native validity" if program.valid?(values).nil?
    abort "unsupported native diagnostics" if program.diagnostics(values).nil?
    1000.times { native.public_send(method, values) }
    warmed = coderange.call(values.first)
    samples = SchemuraiBenchmark::Measurement.samples(iterations: iterations, batch: batch,
      clock: Process::CLOCK_THREAD_CPUTIME_ID) { native.public_send(method, values) }
    after = coderange.call(values.first)
    actual = native.public_send(method, values)
    abort "incorrect native result" unless ((method == :valid?) ? actual : actual.valid?) == expected
    errors = native.validate(values).errors
    vm = validators.fetch(:vm)
    abort "different VM result" unless vm.valid?(values) == expected
    abort "different VM errors" unless vm.validate(values).errors == errors
    name = "#{source} / #{expected ? "valid" : "invalid"} / #{method}"
    median = SchemuraiBenchmark::Measurement.median(samples)
    results[name] = {seconds: {native: median}, samples: samples, coderange: {before: before, warmed: warmed, after: after}}
    puts "%s: native %.2f µs; coderange %s / %s / %s" % [name, median * 1e6, before, warmed, after]
  end
end
report = {ruby: RUBY_DESCRIPTION, width: width, iterations: iterations, batch: batch, results: results}
File.write(ENV.fetch("BENCHMARK_JSON"), JSON.pretty_generate(report)) if ENV.key?("BENCHMARK_JSON")
