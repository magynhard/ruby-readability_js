<div align="center">
  <img src="doc/_assets/logo.png" alt="readability_js logo" width="160">
</div>

# ReadabilityJS for Ruby

[![Gem](https://img.shields.io/gem/v/readability_js?color=default&style=plastic&logo=ruby&logoColor=red)](https://rubygems.org/gems/readability_js)
![downloads](https://img.shields.io/gem/dt/readability_js?color=blue&style=plastic)
[![License: MIT](https://img.shields.io/badge/License-MIT-gold.svg?style=plastic&logo=mit)](LICENSE)

> Clean up web pages and extract the main content, powered by Mozilla Readability.

Ruby wrapper gem for [`@mozilla/readability`](https://github.com/mozilla/readability) (`0.6.0`) and `jsdom` (`27.0.1`), executed in Node.js via [nodo](https://github.com/mtgrosser/nodo) without mutating global `Nodo` configuration.

# Contents

* [Installation](#installation)
* [Usage Examples](#usage)
* [Options](#options)
* [Parse Response](#response)
* [RBS Types](#rbs)
* [Documentation](#documentation)
* [Contributing](#contributing)

<a name="installation"></a>
## Installation

### Prerequisites

Node.js `>= 20.x` must be installed and available on `PATH`.

### Gem

Requires Ruby `>= 3.0.0`. Add this line to your application's `Gemfile`:

```ruby
gem 'readability_js'
```

And execute:

```bash
bundle install
```

Or install it directly:

```bash
gem install readability_js
```

<a name="usage"></a>
## Usage Examples

### Original parse (`ReadabilityJs.parse`)

Calls Mozilla Readability directly and normalizes response keys to `snake_case`. Returns `nil` when no readable article can be extracted (e.g. empty HTML).

```ruby
require 'readability_js'

html = File.read('my_article.html')
result = ReadabilityJs.parse(html, url: 'https://example.com/my-article')
puts result['title'] if result
```

### Extended parse (`ReadabilityJs.parse_extended`)

Runs `ReadabilityJs::Extended` pre- and post-processing: strips `DEFAULT_SELECTOR_BLACKLIST` (plus your `blacklist_selectors:`), returns a clean HTML fragment (without `<!DOCTYPE>` / `<html>` / `<body>`), extracts `image_url`, and produces beautified `markdown_content`. Missing metadata fields such as `byline` remain `nil`.

```ruby
require 'readability_js'

html = File.read('my_article.html')
result = ReadabilityJs.parse_extended(
  html,
  url: 'https://example.com/my-article',
  blacklist_selectors: ['.advertisement', '#sponsored']
)
puts result['markdown_content'] if result
```

### Check readerability (`is_probably_readerable` / `probably_readerable?`)

Checks quickly whether a document looks like an article without performing a full parse:

```ruby
require 'readability_js'

ReadabilityJs.probably_readerable?(html)
# => true

# With custom thresholds and visibility checker (trusted JS only!)
checker = <<~JS
  (node) => {
    const style = node.ownerDocument.defaultView.getComputedStyle(node);
    return Boolean(style && style.display !== 'none' && style.visibility !== 'hidden');
  }
JS

ReadabilityJs.is_probably_readerable(
  html,
  min_content_length: 200,
  min_score: 25,
  visibility_checker: checker
)
```

<a name="options"></a>
## Options

All Readability options use Ruby `snake_case`:

| Option | Type | Default | Applies to | Description |
| --- | --- | --- | --- | --- |
| `url:` | `String, nil` | `nil` | `parse`, `parse_extended` | Base URL used by `jsdom` to resolve relative links. |
| `debug:` | `Boolean` | `false` | `parse`, `parse_extended` | Enable Readability debug output. |
| `max_elems_to_parse:` | `Integer` | `0` | `parse`, `parse_extended` | Maximum DOM elements to parse (`0` = unlimited). |
| `nb_top_candidates:` | `Integer` | `5` | `parse`, `parse_extended` | Number of top candidate nodes to consider (upstream treats `0` as default `5`). |
| `char_threshold:` | `Integer` | `500` | `parse`, `parse_extended` | Minimum character count for extracted content (upstream treats `0` as default `500`). |
| `classes_to_preserve:` | `Array<String>` | `[]` | `parse`, `parse_extended` | CSS classes kept in output HTML. |
| `keep_classes:` | `Boolean` | `false` | `parse`, `parse_extended` | Preserve all CSS classes in output HTML. |
| `disable_json_ld:` | `Boolean` | `false` | `parse`, `parse_extended` | Disable JSON-LD metadata extraction. |
| `serializer:` | `String, nil` | `nil` | `parse`, `parse_extended` | Trusted JS function expression `(node) => ...` (no trailing semicolon). |
| `allowed_video_regex:` | `Regexp, String, nil` | `nil` | `parse`, `parse_extended` | JS-compatible regex matching allowed video embed URLs (no `/x`, `\A`, `\z`, `\Z`; `allow_video_regex:` kept as deprecated alias). |
| `link_density_modifier:` | `Numeric` | `0` | `parse`, `parse_extended` | Offset added to Readability's link density thresholds. |
| `blacklist_selectors:` | `Array<String>, String, nil` | `[]` | `parse_extended` | Extra CSS selectors removed before parsing. |
| `min_content_length:` | `Integer` | `140` | `is_probably_readerable` / `probably_readerable?` | Minimum content length. |
| `min_score:` | `Integer` | `20` | `is_probably_readerable` / `probably_readerable?` | Minimum readability score. |
| `visibility_checker:` | `String, nil` | `nil` | `is_probably_readerable` / `probably_readerable?` | Trusted JS function expression `(node) => boolean` (no trailing semicolon). |

> **Security note:** `serializer:` and `visibility_checker:` are evaluated as JavaScript inside Node.js — only pass trusted code.

<a name="response"></a>
## Parse Response

`parse` and `parse_extended` return a `Hash` with `snake_case` string keys (or `nil` if the document is unreadable):

```ruby
{
  'title' => 'Article Title',
  'content' => '<div id="readability-page-1" class="page">...</div>', # parse_extended prepends <h1> if missing
  'text_content' => 'Plain text content',
  'markdown_content' => "# Article Title\n\nMarkdown content", # parse_extended only
  'length' => 1234,
  'excerpt' => 'This is an excerpt of the article...',
  'byline' => nil,
  'dir' => 'ltr',
  'site_name' => 'example.com',
  'lang' => 'en',
  'published_time' => '2024-01-01T12:00:00Z',
  'image_url' => 'https://example.com/image.jpg' # parse_extended only, when found
}
```

<a name="rbs"></a>
## RBS Types

Optional RBS type signatures are bundled in `sig/readability_js.rbs`. Validate them with:

```bash
bundle exec rake rbs
```

<a name="documentation"></a>
## Documentation

- RubyDoc: https://rubydoc.info/github/magynhard/ruby-readability_js
- Upstream Mozilla Readability: https://github.com/mozilla/readability

<a name="contributing"></a>
## Contributing

Bug reports and pull requests are welcome on GitHub at https://github.com/magynhard/ruby-readability_js.

This project is intended to be a safe, welcoming space for collaboration, and contributors are expected to adhere to the [Contributor Covenant](https://contributor-covenant.org) code of conduct.
