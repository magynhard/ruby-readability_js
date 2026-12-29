# frozen_string_literal: true

require 'bundler/gem_tasks'
require 'rspec/core/rake_task'

task :default do
  system 'rake --tasks'
end

RSpec::Core::RakeTask.new(:spec)

desc 'Run the RSpec test suite'
task test: :spec

desc 'Validate optional RBS type signatures'
task :rbs do
  success = Bundler.with_unbundled_env do
    system('rbs', '-I', 'sig', 'validate')
  end
  if success.nil?
    abort("Could not execute 'rbs' (ensure it is installed on PATH)")
  elsif !success
    abort('RBS validation failed')
  end
end
