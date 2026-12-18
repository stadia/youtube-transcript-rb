# frozen_string_literal: true

require "bundler/gem_tasks"
task default: %i[]

namespace :rbs do
  desc "Validate the RBS signatures in sig/"
  task :validate do
    sh "rbs", "-I", "sig", "validate"
  end

  # Specs tagged :invalid_arguments pass values outside the signatures on purpose
  # (to test runtime validation), so they are excluded here.
  desc "Run the specs with RBS runtime type checks on YoutubeRb::*"
  task :test do
    env = {
      "RUBYOPT" => "#{ENV.fetch('RUBYOPT', '')} -rrbs/test/setup".strip,
      "RBS_TEST_TARGET" => "YoutubeRb::*",
      "RBS_TEST_OPT" => "-I #{File.expand_path('sig', __dir__)}",
      "RBS_TEST_DOUBLE_SUITE" => "rspec",
      "RBS_TEST_LOGLEVEL" => "error",
      "RBS_TEST_SAMPLE_SIZE" => "ALL"
    }
    sh env, "rspec", "--tag", "~invalid_arguments"
  end
end
