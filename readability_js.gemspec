# frozen_string_literal: true

lib = File.expand_path('lib', __dir__)
$LOAD_PATH.unshift(lib) unless $LOAD_PATH.include?(lib)
require 'readability_js/version'

Gem::Specification.new do |spec|
  spec.name        = 'readability_js'
  spec.version     = ReadabilityJs::VERSION
  spec.authors     = ['Matthäus Beyrle']
  spec.email       = ['readability_js.gemspec@mail.magynhard.de']
  spec.license     = 'MIT'

  spec.summary     = 'Clean up web pages and extract the main content, powered by Mozilla Readability'
  spec.description = 'ReadabilityJs is a Ruby wrapper gem for Mozilla @mozilla/readability and jsdom executed via Nodo, enabling accurate main-content extraction, readability checks, and Markdown cleanup from Ruby.'
  spec.homepage    = 'https://github.com/magynhard/ruby-readability_js'

  spec.metadata = {
    'allowed_push_host' => 'https://rubygems.org',
    'homepage_uri'      => spec.homepage,
    'source_code_uri'   => spec.homepage,
    'changelog_uri'     => "#{spec.homepage}/blob/master/CHANGELOG.md",
    'bug_tracker_uri'   => "#{spec.homepage}/issues"
  }

  spec.files = Dir.chdir(__dir__) do
    `git ls-files -z`.split("\x0").reject do |f|
      f.match?(%r{\A(?:test|spec|features|bin|cli|playground|pkg|tmp)/}) ||
        f.match?(%r{\A\.(?:git|rspec|idea|vscode)}) ||
        f.match?(%r{\A(?:AGENTS\.md|Gemfile|Rakefile$)}) ||
        f.end_with?('.gem') ||
        f.match?(%r{\Alib/readability_js/node/(?:readability-example\.js|yarn\.lock)\z})
    end
  end

  spec.bindir        = 'exe'
  spec.executables   = []
  spec.require_paths = ['lib']
  spec.required_ruby_version = '>= 3.0.0'

  # Runtime dependencies
  spec.add_runtime_dependency 'nodo',             '~> 1.8'
  spec.add_runtime_dependency 'reverse_markdown', '~> 3.0'
  spec.add_runtime_dependency 'nokogiri',         '~> 1.18'

  # Development dependencies
  spec.add_development_dependency 'bundler', '>= 2.0'
  spec.add_development_dependency 'rake',    '>= 10.0'
  spec.add_development_dependency 'rspec',   '>= 3.0'
end
