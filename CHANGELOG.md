# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [0.1.0] - 2026-12-29

### Added

- Proper `allowed_video_regex:` option (supporting Ruby `Regexp` and `String`) while keeping `allow_video_regex:` as a deprecated alias.
- Optional RBS type signatures in `sig/readability_js.rbs` validated via `bundle exec rake rbs`.
- Project logo (`doc/_assets/logo.svg` and `doc/_assets/logo.png`) embedded in `README.md`.
- Comprehensive RSpec suite (`spec/readability_js_spec.rb`, `spec/extended_spec.rb`) covering `parse`, `parse_extended`, all options, all 15 top-level news fixtures plus `short/golem.html`, `is_probably_readerable` / `probably_readerable?`, error handling, ReDoS safety, and `Extended` unit tests without `tmp/` file writes or STDOUT noise.
- `AGENTS.md` repository instructions and full `README.md` option documentation (replacing `# TODO`).

### Changed

- Returned clean HTML fragments from `ReadabilityJs.parse_extended` using `Nokogiri::HTML::DocumentFragment` instead of wrapping output in `<!DOCTYPE HTML 4.0 Transitional><html><body>...</body></html>`.
- Preserved `nil` metadata fields (`byline`, `excerpt`, `text_content`, `site_name`, `published_time`) in `parse_extended` instead of coercing `nil` to `""`.
- Loaded vendored `@mozilla/readability` (`0.6.0`) and `jsdom` (`27.0.1`) via absolute paths in `lib/readability_js/nodo.rb` using `Nodo::Core.instance` and `jsdom.VirtualConsole` with `doc.window.close()` cleanup — without mutating global `Nodo.modules_root` or `Nodo.logger`.
- Preserved `<style>` tags in `is_probably_readerable` when a custom `visibility_checker` is provided so `getComputedStyle` works on stylesheet rules.
- Moved `ReadabilityJs::Error` to `lib/readability_js/errors.rb` and removed unused `lib/custom_errors/`.
- Removed unused `ostruct` runtime dependency, hard-pinned `colorize` / `pry` dev dependencies, broken `rake cli_nodo` task, `cli/pry.rb`, and unused `require 'uri'`, `'net/http'`, `'json'`.
- Cleaned `readability_js.gemspec` (`spec.files`, metadata URIs, `bundler >= 2.0`), made `bin/console` executable, and un-ignored `doc/_assets/` in `.gitignore`.

### Fixed

- Fixed crash (`undefined method 'key?' for nil`) when Readability returns `nil` on empty or unreadable HTML in both `parse` and `parse_extended`.
- Fixed typo `linkDensitiyModifier` → `linkDensityModifier` so `link_density_modifier:` actually takes effect.
- Fixed wrong option name/type `allowVideoRegex` → `allowedVideoRegex` converted to a JS `RegExp`.
- Fixed `serializer:` evaluation and validated both `serializer:` and `visibility_checker:` return functions (via `new Function`).
- Fixed dead-code ordering in `Extended.after_cleanup` so Markdown image fallback runs after `markdown_content` is generated, and replaced `"lead_image_url"` check with `"image_url"`.
- Fixed ReDoS catastrophic backtracking in `clean_up_html` (`/<!--\s*(?:\[|\]|)*\s*-->/` → `/<!--[\s\[\]]*-->/`).
- Fixed HTML injection / missing escaping when inserting `<h1>` title and `<img src>` lead image in `beautify_html_and_text`, and fixed `<h[12]\b` heading detection.
- Fixed backslash corruption (`\1`, `\&`) when restoring preserved `<pre>`/`<code>` blocks and inserting Markdown lead images.
- Fixed plain-text `a > b` corruption in `text_content`, `excerpt`, and `byline` by separating `clean_up_text` from `clean_up_html`.
- Fixed Markdown link spacing regex touching image syntax (`(?<!!)`) and fenced code blocks.
- Rejected unsafe `javascript:`, `vbscript:`, and `data:` lead image URLs and validated CSS selectors in `blacklist_selectors:`.
- Made internal helper methods genuinely private (`class << self; private`) and froze `Extended::DEFAULT_SELECTOR_BLACKLIST`.

## [0.0.7] - 2025-10-26

### Added

- Extended `DEFAULT_SELECTOR_BLACKLIST` and made it extendable via `blacklist_selectors:` parameter.

## [0.0.6] - 2025-10-26

### Fixed

- Fallback for empty HTML and improved image recognition in Markdown.

## [0.0.5] - 2025-10-26

### Fixed

- Ensured `html` is handled as a string in `clean_up_comments`.

## [0.0.4] - 2025-10-26

### Fixed

- Stopped adding `image_url` to `text_content` output.

## [0.0.3] - 2025-10-26

### Added

- Completed `is_probably_readerable` / `probably_readerable?` implementation including `visibility_checker` support.

## [0.0.2] - 2025-10-25

### Changed

- Extended selector blacklist and refined text beautification.

## [0.0.1] - 2025-10-25

### Added

- Initial release with basic wrapper around Mozilla Readability via Nodo.
