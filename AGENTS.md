# Repository Instructions

## Setup And Checks

- Install dependencies with `bundle install` (Node.js `>= 20` required on `PATH`).
- Run the RSpec suite with `bundle exec rspec --order rand`.
- Validate optional RBS signatures with `bundle exec rake rbs`.

## Architecture And Conventions

- `lib/readability_js/nodo.rb` loads vendored `@mozilla/readability` (`0.6.0`) and `jsdom` (`27.0.1`) from `lib/readability_js/node/node_modules/` via absolute paths — never mutate global `Nodo.modules_root` or `Nodo.logger`.
- Do not upgrade vendored `jsdom` past `27.x` unless Node.js version requirements are intentionally raised.
- `ReadabilityJs.parse_extended` returns a clean HTML fragment (`Nokogiri::HTML::DocumentFragment`), never a DOCTYPE/html/body wrapper, and preserves `nil` metadata fields.
- Keep internal helper methods truly private inside `class << self; private`.
- Keep specs free of `tmp/` file writes and STDOUT noise.
- Brand logo assets live in `doc/_assets/` (`logo.svg`, `logo.png`) once selected and are referenced from `README.md`.
