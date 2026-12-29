# frozen_string_literal: true

require 'nodo'

module ReadabilityJs
  # Nodo bridge executing vendored `@mozilla/readability` and `jsdom` in Node.js.
  # Uses absolute module paths so it never mutates global `Nodo.modules_root` or
  # `Nodo.logger` of the host application.
  class Nodo < ::Nodo::Core
    NODE_MODULES_PATH       = File.expand_path('node/node_modules', __dir__).freeze
    READABILITY_MODULE_PATH = File.join(NODE_MODULES_PATH, '@mozilla/readability').freeze
    JSDOM_MODULE_PATH       = File.join(NODE_MODULES_PATH, 'jsdom').freeze
    INSTANCE_MUTEX          = Mutex.new

    require readability: READABILITY_MODULE_PATH
    require jsdom: JSDOM_MODULE_PATH

    # Thread-safe singleton accessor avoiding cold-start double instantiation.
    #
    # @return [ReadabilityJs::Nodo]
    def self.instance
      INSTANCE_MUTEX.synchronize { super }
    end

    # Parse an HTML string via Mozilla Readability in Node.js.
    #
    # @param html [String] HTML document string
    # @param url [String, nil] optional base URL used for resolving relative links
    # @param debug [Boolean] enable Readability debug logging
    # @param max_elems_to_parse [Integer] maximum elements to parse (`0` = no limit)
    # @param nb_top_candidates [Integer] number of top candidates to evaluate (upstream treats `0` as default `5`)
    # @param char_threshold [Integer] minimum character count for extracted content (upstream treats `0` as default `500`)
    # @param classes_to_preserve [Array<String>] CSS classes to preserve in output HTML
    # @param keep_classes [Boolean] keep all CSS classes in output HTML
    # @param disable_json_ld [Boolean] disable JSON-LD metadata extraction
    # @param serializer [String, nil] trusted JavaScript function expression `(node) => ...` (no trailing semicolon)
    # @param allowed_video_regex [Regexp, String, nil] JS-compatible regex matching allowed video embed URLs (no `/x`, `\A`, `\z`, `\Z`)
    # @param allow_video_regex [Regexp, String, nil] deprecated alias for `allowed_video_regex`
    # @param link_density_modifier [Numeric] modifier added to link density thresholds
    # @return [Hash{String => Object}, nil] raw Readability result hash or `nil` when unreadable
    # @raise [ArgumentError] on invalid parameter types, unsupported regex features, or conflicting video regex options
    # @raise [ReadabilityJs::Error] if Node.js / Nodo execution fails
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
      _validate_html!(html)
      _validate_js_callback!(serializer, 'serializer')
      if !allowed_video_regex.nil? && !allow_video_regex.nil?
        raise ArgumentError, "Pass either 'allowed_video_regex' or deprecated 'allow_video_regex', not both."
      end

      video_regex = _serialize_regex(allowed_video_regex.nil? ? allow_video_regex : allowed_video_regex)

      instance.parse(
        html,
        url,
        debug,
        max_elems_to_parse,
        nb_top_candidates,
        char_threshold,
        classes_to_preserve,
        keep_classes,
        disable_json_ld,
        serializer,
        video_regex,
        link_density_modifier
      )
    rescue ::Nodo::Error => e
      _reraise_error(e)
    end

    # Determine whether an HTML document is probably readerable without full parsing.
    #
    # `<style>` tags are removed via the DOM only when `visibility_checker` is `nil`,
    # preserving stylesheet rules for `getComputedStyle(node)` checks.
    #
    # @param html [String] HTML document string
    # @param min_content_length [Integer] minimum node text length
    # @param min_score [Integer] minimum readability score
    # @param visibility_checker [String, nil] trusted JavaScript function expression `(node) => boolean` (no trailing semicolon)
    # @return [Boolean] `true` if probably readerable, `false` otherwise
    # @raise [ArgumentError] on invalid parameter types
    # @raise [ReadabilityJs::Error] if Node.js / Nodo execution fails
    def self.is_probably_readerable(html, min_content_length: 140, min_score: 20, visibility_checker: nil)
      _validate_html!(html)
      _validate_js_callback!(visibility_checker, 'visibility_checker')

      instance.is_probably_readerable(html, min_content_length, min_score, visibility_checker)
    rescue ::Nodo::Error => e
      _reraise_error(e)
    end

    # Backward-compatible alias forwarding to {.is_probably_readerable}.
    #
    # @param html [String] HTML document string
    # @param kwargs [Hash] keyword options forwarded to {.is_probably_readerable}
    # @return [Boolean]
    def self.probably_readerable(html, **kwargs)
      is_probably_readerable(html, **kwargs)
    end

    function :parse, <<~JS
      async (html, url, debug, maxElemsToParse, nbTopCandidates, charThreshold, classesToPreserve, keepClasses, disableJSONLD, serializer, allowedVideoRegex, linkDensityModifier) => {
        const jsdomOptions = { virtualConsole: new jsdom.VirtualConsole() };
        if (url) {
          jsdomOptions.url = url;
        }
        const doc = new jsdom.JSDOM(html, jsdomOptions);
        try {
          doc.window.document.querySelectorAll('style').forEach((el) => el.remove());

          const readabilityOptions = {};
          if (debug !== undefined && debug !== null) readabilityOptions.debug = debug;
          if (maxElemsToParse !== undefined && maxElemsToParse !== null) readabilityOptions.maxElemsToParse = maxElemsToParse;
          if (nbTopCandidates !== undefined && nbTopCandidates !== null) readabilityOptions.nbTopCandidates = nbTopCandidates;
          if (charThreshold !== undefined && charThreshold !== null) readabilityOptions.charThreshold = charThreshold;
          if (classesToPreserve !== undefined && classesToPreserve !== null) readabilityOptions.classesToPreserve = classesToPreserve;
          if (keepClasses !== undefined && keepClasses !== null) readabilityOptions.keepClasses = keepClasses;
          if (disableJSONLD !== undefined && disableJSONLD !== null) readabilityOptions.disableJSONLD = disableJSONLD;
          if (serializer !== undefined && serializer !== null) {
            const fn = new Function('return (\\n' + serializer + '\\n)')();
            if (typeof fn !== 'function') {
              throw new TypeError("Option 'serializer' must evaluate to a function");
            }
            readabilityOptions.serializer = fn;
          }
          if (allowedVideoRegex !== undefined && allowedVideoRegex !== null) {
            readabilityOptions.allowedVideoRegex = new RegExp(allowedVideoRegex.source, allowedVideoRegex.flags);
          }
          if (linkDensityModifier !== undefined && linkDensityModifier !== null) {
            readabilityOptions.linkDensityModifier = linkDensityModifier;
          }
          const reader = new readability.Readability(doc.window.document, readabilityOptions);
          return reader.parse();
        } finally {
          doc.window.close();
        }
      }
    JS

    function :is_probably_readerable, <<~JS
      async (html, minContentLength, minScore, visibilityChecker) => {
        const doc = new jsdom.JSDOM(html, { virtualConsole: new jsdom.VirtualConsole() });
        try {
          const readabilityOptions = {};
          if (minContentLength !== undefined && minContentLength !== null) readabilityOptions.minContentLength = minContentLength;
          if (minScore !== undefined && minScore !== null) readabilityOptions.minScore = minScore;
          if (visibilityChecker !== undefined && visibilityChecker !== null) {
            const fn = new Function('return (\\n' + visibilityChecker + '\\n)')();
            if (typeof fn !== 'function') {
              throw new TypeError("Option 'visibility_checker' must evaluate to a function");
            }
            readabilityOptions.visibilityChecker = fn;
          } else {
            doc.window.document.querySelectorAll('style').forEach((el) => el.remove());
          }
          return readability.isProbablyReaderable(doc.window.document, readabilityOptions);
        } finally {
          doc.window.close();
        }
      }
    JS

    class << self
      private

      def _validate_html!(html)
        return if html.is_a?(String)

        raise ArgumentError, "Given parameter 'html' must be a String, got #{html.class}."
      end

      def _validate_js_callback!(code, name)
        return if code.nil? || code.is_a?(String)

        raise ArgumentError, "Given option '#{name}' must be nil or a String, got #{code.class}."
      end

      def _serialize_regex(regex)
        return nil if regex.nil?

        if regex.is_a?(String)
          _validate_js_regex_source!(regex)
          return { 'source' => regex, 'flags' => '' }
        end

        if regex.is_a?(Regexp)
          unless (regex.options & Regexp::EXTENDED).zero?
            raise ArgumentError, "Option 'allowed_video_regex' does not support Regexp::EXTENDED (/x)."
          end

          _validate_js_regex_source!(regex.source)
          flags = +''
          flags << 'i' unless (regex.options & Regexp::IGNORECASE).zero?
          flags << 's' unless (regex.options & Regexp::MULTILINE).zero?
          return { 'source' => regex.source, 'flags' => flags }
        end

        raise ArgumentError, "Option 'allowed_video_regex' must be nil, String, or Regexp, got #{regex.class}."
      end

      def _validate_js_regex_source!(source)
        return unless source.match?(/(?<!\\)(?:\\\\)*\\[AzZ]/)

        raise ArgumentError, "Option 'allowed_video_regex' does not support Ruby-only anchors (\\A, \\z, \\Z); use ^ or $."
      end

      def _reraise_error(error)
        wrapped = ReadabilityJs::Error.new(error.message)
        wrapped.set_backtrace(error.backtrace) if error.backtrace
        raise wrapped
      end
    end

    private

    # Suppress duplicate logging into the host application's global `Nodo.logger`;
    # JS errors are raised directly as `ReadabilityJs::Error`.
    def log_exception(_exception)
      nil
    end
  end
end
