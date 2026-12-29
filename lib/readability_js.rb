# frozen_string_literal: true

require 'reverse_markdown'
require 'nokogiri'
require 'securerandom'
require 'uri'

require_relative 'readability_js/version'
require_relative 'readability_js/errors'
require_relative 'readability_js/nodo'
require_relative 'readability_js/extended'

# Ruby wrapper for Mozilla's `@mozilla/readability` and `jsdom` executed in Node.js via Nodo.
#
# @example Extract main article content
#   result = ReadabilityJs.parse(html, url: 'https://example.com/article')
#   puts result['title'] if result
#
# @example Extract cleaned HTML fragment, Markdown, and lead image
#   result = ReadabilityJs.parse_extended(html, blacklist_selectors: ['.advertisement'])
#   puts result['markdown_content'] if result
module ReadabilityJs
  # Parse an HTML document and extract its main content using Mozilla's Readability library.
  #
  # Returns `nil` when Readability cannot extract an article (for example on empty HTML).
  # Note: `serializer` is evaluated as JavaScript inside Node.js — only pass trusted code.
  #
  # @param html [String] HTML document string
  # @param url [String, nil] optional document URL used for resolving relative links
  # @param debug [Boolean] enable debug logging inside Readability
  # @param max_elems_to_parse [Integer] maximum number of elements to parse (`0` = no limit)
  # @param nb_top_candidates [Integer] number of top candidates to consider
  # @param char_threshold [Integer] minimum number of characters for extracted content
  # @param classes_to_preserve [Array<String>] CSS classes to preserve in output HTML
  # @param keep_classes [Boolean] keep original CSS classes in output HTML
  # @param disable_json_ld [Boolean] disable JSON-LD metadata parsing
  # @param serializer [String, nil] trusted JavaScript function expression `(node) => ...`
  # @param allowed_video_regex [Regexp, String, nil] regex matching allowed video embed URLs
  # @param allow_video_regex [Regexp, String, nil] deprecated alias for `allowed_video_regex`
  # @param link_density_modifier [Numeric] modifier added to Readability link density thresholds
  # @return [Hash{String => Object}, nil] snake_case result hash or `nil` when unreadable
  # @raise [ArgumentError] on invalid parameter types or conflicting video regex options
  # @raise [ReadabilityJs::Error] if Node.js / Nodo execution fails
  #
  # @example Parse with custom URL and link density modifier
  #   ReadabilityJs.parse(html, url: 'https://example.com/post', link_density_modifier: 0.1)
  def self.parse(
    html,
    url: nil,
    debug: false,
    max_elems_to_parse: 0,
    nb_top_candidates: 5,
    char_threshold: 500,
    classes_to_preserve: [],
    keep_classes: false,
    disable_json_ld: false,
    serializer: nil,
    allowed_video_regex: nil,
    allow_video_regex: nil,
    link_density_modifier: 0
  )
    result = ReadabilityJs::Nodo.parse(
      html,
      url: url,
      debug: debug,
      max_elems_to_parse: max_elems_to_parse,
      nb_top_candidates: nb_top_candidates,
      char_threshold: char_threshold,
      classes_to_preserve: classes_to_preserve,
      keep_classes: keep_classes,
      disable_json_ld: disable_json_ld,
      serializer: serializer,
      allowed_video_regex: allowed_video_regex,
      allow_video_regex: allow_video_regex,
      link_density_modifier: link_density_modifier
    )
    normalize_result(result)
  end

  # Like {.parse}, with pre- and post-processing via {ReadabilityJs::Extended}.
  #
  # Produces a clean HTML fragment (without DOCTYPE/html/body wrappers), a beautified
  # `markdown_content` field, and an extracted `image_url` when available.
  # Preserves `nil` for missing metadata fields such as `byline`, `site_name`, and `published_time`.
  #
  # @param html [String] HTML document string
  # @param url [String, nil] optional document URL used for resolving relative links
  # @param debug [Boolean] enable debug logging inside Readability
  # @param max_elems_to_parse [Integer] maximum number of elements to parse (`0` = no limit)
  # @param nb_top_candidates [Integer] number of top candidates to consider
  # @param char_threshold [Integer] minimum number of characters for extracted content
  # @param classes_to_preserve [Array<String>] CSS classes to preserve in output HTML
  # @param keep_classes [Boolean] keep original CSS classes in output HTML
  # @param disable_json_ld [Boolean] disable JSON-LD metadata parsing
  # @param serializer [String, nil] trusted JavaScript function expression `(node) => ...`
  # @param allowed_video_regex [Regexp, String, nil] regex matching allowed video embed URLs
  # @param allow_video_regex [Regexp, String, nil] deprecated alias for `allowed_video_regex`
  # @param link_density_modifier [Numeric] modifier added to Readability link density thresholds
  # @param blacklist_selectors [Array<String>, String, nil] additional CSS selectors removed before parsing
  # @return [Hash{String => Object}, nil] enriched result hash or `nil` when unreadable
  # @raise [ArgumentError] on invalid parameter types or CSS selectors
  # @raise [ReadabilityJs::Error] if Node.js / Nodo execution fails
  #
  # @example Parse with extra blacklist selectors
  #   ReadabilityJs.parse_extended(html, blacklist_selectors: ['.advertisement', '#sponsored'])
  def self.parse_extended(
    html,
    url: nil,
    debug: false,
    max_elems_to_parse: 0,
    nb_top_candidates: 5,
    char_threshold: 500,
    classes_to_preserve: [],
    keep_classes: false,
    disable_json_ld: false,
    serializer: nil,
    allowed_video_regex: nil,
    allow_video_regex: nil,
    link_density_modifier: 0,
    blacklist_selectors: []
  )
    cleaned_html = Extended.before_cleanup(html, blacklist_selectors: blacklist_selectors)
    result = parse(
      cleaned_html,
      url: url,
      debug: debug,
      max_elems_to_parse: max_elems_to_parse,
      nb_top_candidates: nb_top_candidates,
      char_threshold: char_threshold,
      classes_to_preserve: classes_to_preserve,
      keep_classes: keep_classes,
      disable_json_ld: disable_json_ld,
      serializer: serializer,
      allowed_video_regex: allowed_video_regex,
      allow_video_regex: allow_video_regex,
      link_density_modifier: link_density_modifier
    )
    Extended.after_cleanup(result, html)
  end

  # Decide whether a document is probably readerable without running a full parse.
  #
  # Note: `visibility_checker` is evaluated as JavaScript inside Node.js — only pass trusted code.
  #
  # @param html [String] HTML document string
  # @param min_content_length [Integer] minimum content length to consider readerable
  # @param min_score [Integer] minimum readability score to consider readerable
  # @param visibility_checker [String, nil] trusted JavaScript function expression `(node) => boolean`
  # @return [Boolean] `true` if the document is probably readerable, `false` otherwise
  # @raise [ArgumentError] on invalid parameter types
  # @raise [ReadabilityJs::Error] if Node.js / Nodo execution fails
  #
  # @example Check readerability with a custom visibility checker
  #   checker = '(node) => node.ownerDocument.defaultView.getComputedStyle(node).display !== "none"'
  #   ReadabilityJs.is_probably_readerable(html, min_content_length: 200, min_score: 25, visibility_checker: checker)
  def self.is_probably_readerable(html, min_content_length: 140, min_score: 20, visibility_checker: nil)
    ReadabilityJs::Nodo.is_probably_readerable(
      html,
      min_content_length: min_content_length,
      min_score: min_score,
      visibility_checker: visibility_checker
    )
  end

  # Ruby-idiomatic alias for {.is_probably_readerable}.
  #
  # @param html [String] HTML document string
  # @param min_content_length [Integer] minimum content length to consider readerable
  # @param min_score [Integer] minimum readability score to consider readerable
  # @param visibility_checker [String, nil] trusted JavaScript function expression `(node) => boolean`
  # @return [Boolean] `true` if the document is probably readerable, `false` otherwise
  # @raise [ArgumentError] on invalid parameter types
  # @raise [ReadabilityJs::Error] if Node.js / Nodo execution fails
  #
  # @example
  #   ReadabilityJs.probably_readerable?(html)
  def self.probably_readerable?(html, min_content_length: 140, min_score: 20, visibility_checker: nil)
    is_probably_readerable(
      html,
      min_content_length: min_content_length,
      min_score: min_score,
      visibility_checker: visibility_checker
    )
  end

  class << self
    private

    def normalize_result(result)
      return nil if result.nil?

      normalized = result.dup
      normalized['text_content'] = normalized.delete('textContent') if normalized.key?('textContent')
      normalized['site_name'] = normalized.delete('siteName') if normalized.key?('siteName')
      normalized['published_time'] = normalized.delete('publishedTime') if normalized.key?('publishedTime')
      normalized
    end
  end
end
