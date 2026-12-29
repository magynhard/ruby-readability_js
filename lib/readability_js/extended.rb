# frozen_string_literal: true

module ReadabilityJs
  # Pre- and post-processing pipeline used by {ReadabilityJs.parse_extended}.
  class Extended
    # Default CSS selectors stripped from HTML before invoking Mozilla Readability.
    DEFAULT_SELECTOR_BLACKLIST = [
      '.Article-Partner',
      '.Article-Partner-Text',
      '.Article-Comments-Button',
      '#isl-5-AdCarousel',
      '#isl-10-ArticleComments',
      '*[data-element-tracking-name]',
      "*[aria-label='Anzeige']",
      "nav[aria-label='breadcrumb']",
      'a-video',
      'a-gift',
      'a-collapse',
      'a-opt-in',
      "[data-area='related_articles']",
      '.c-inline-teaser-list',
      "[width='1'][height='1']",
      '.go-alink-list',
      "[data-external-selector='related-articles-entries']",
      '.BigBox',
      '.id-Breadcrumb-item',
      '.id-Story-interactionBar',
      'revenue-reel',
      '.id-StoryElement-factBox',
      '.breadcrumb',
      '.teaser',
      '.group-teaserblock__items',
      '.title__kicker',
      'ws-adtag',
      "[data-for='webelement_bio']",
      "[data-for='webelement_citation']",
      '#articleTeaser',
      '.article-produktteaser-container',
      "[x-data='{}']",
      '#komune',
      '.community',
      '.article-head__topline',
      '.article__audioicon',
      '.auplayer'
    ].freeze

    BLOCK_TAGS_PATTERN = 'address|article|aside|blockquote|dd|div|dl|dt|fieldset|figcaption|figure|footer|form|h[1-6]|header|hgroup|hr|li|main|nav|ol|p|pre|section|table|tbody|td|tfoot|th|thead|tr|ul'

    # Remove blacklisted selectors from `html` before running Readability.
    #
    # @param html [String] source HTML document
    # @param blacklist_selectors [Array<String>, String, nil] additional CSS selectors to remove
    # @return [String] cleaned HTML string
    # @raise [ArgumentError] if `html` is not a String, `blacklist_selectors` is invalid, or a CSS selector is malformed
    #
    # @example Strip custom ad containers before parsing
    #   ReadabilityJs::Extended.before_cleanup(html, blacklist_selectors: ['.advertisement', '#sponsored'])
    def self.before_cleanup(html, blacklist_selectors: [])
      pre_parser(html, blacklist_selectors: blacklist_selectors)
    end

    # Clean up and enrich a Readability result hash with a clean HTML fragment,
    # beautified Markdown, and extracted lead `image_url`.
    #
    # @param result [Hash{String => Object}, nil] normalized result hash from {ReadabilityJs.parse}
    # @param html [String] original HTML document (inspected for `og:image` / `twitter:image` meta tags)
    # @return [Hash{String => Object}, nil] enriched result hash, or `nil` if `result` is `nil`
    #
    # @example Enrich a parsed result hash
    #   ReadabilityJs::Extended.after_cleanup(result, original_html)
    def self.after_cleanup(result, html)
      return nil if result.nil?

      output = result.dup
      meta_image = extract_meta_image(html)
      if output['image_url'].to_s.strip.empty? && safe_image_url?(meta_image)
        output['image_url'] = meta_image.strip
      end

      clean_up_and_enrich_result(output)
    end

    class << self
      private

      def pre_parser(html, blacklist_selectors: [])
        raise ArgumentError, "Given parameter 'html' must be a String, got #{html.class}." unless html.is_a?(String)

        extras = normalize_blacklist_selectors(blacklist_selectors)
        doc = Nokogiri::HTML(html)

        (DEFAULT_SELECTOR_BLACKLIST + extras).each do |selector|
          next if selector.strip.empty?

          begin
            doc.css(selector).remove
          rescue Nokogiri::CSS::SyntaxError => e
            raise ArgumentError, "Invalid CSS selector #{selector.inspect}: #{e.message}"
          end
        end

        doc.to_html
      end

      def normalize_blacklist_selectors(selectors)
        return [] if selectors.nil?
        return [selectors] if selectors.is_a?(String)

        unless selectors.is_a?(Array) && selectors.all? { |s| s.is_a?(String) }
          raise ArgumentError, "Option 'blacklist_selectors' must be nil, a String, or an Array of Strings."
        end

        selectors
      end

      def safe_image_url?(url)
        return false unless url.is_a?(String)

        cleaned = url.strip
        return false if cleaned.empty?
        return false if cleaned.match?(/[\u0000-\u001f\u007f\s]/)
        return false if cleaned.start_with?('//')
        return false if cleaned.match?(/\A&(?:#\d+|#x[0-9a-f]+|[a-z]+);/i)

        uri = URI.parse(cleaned)
        return true if (uri.is_a?(URI::HTTP) || uri.is_a?(URI::HTTPS)) && !uri.host.to_s.empty?

        uri.scheme.nil? && uri.host.nil? && cleaned.start_with?('/')
      rescue URI::InvalidURIError
        false
      end

      def format_markdown_image_url(url)
        url.strip.gsub('(', '%28').gsub(')', '%29')
      end

      def extract_meta_image(html)
        return nil unless html.is_a?(String) && !html.empty?

        doc = Nokogiri::HTML(html)
        meta_tags = doc.css('meta[property="og:image"], meta[name="og:image"], meta[name="twitter:image"]')
        meta_tags.each do |meta_tag|
          content = meta_tag['content']
          return content.strip if safe_image_url?(content)
        end

        nil
      end

      def extract_dom_image(fragment)
        fragment.css('img[src]').each do |img|
          next unless img.ancestors('pre, code').empty?

          src = img['src']
          return src.strip if safe_image_url?(src)
        end

        nil
      end

      def clean_up_and_enrich_result(result)
        result['content'] = clean_up_html(result['content']) if result['content'].is_a?(String)

        %w[text_content excerpt byline].each do |key|
          result[key] = clean_up_text(result[key]) if result[key].is_a?(String)
        end

        if result['content'].is_a?(String)
          beautify_html_and_text(result)
          result['markdown_content'] = ReverseMarkdown.convert(result['content'])
          beautify_markdown(result)
        end

        result
      end

      def clean_up_text(text)
        copy = text.dup
        copy.gsub!(/\\x3[Cc](?=!--)/, '<')
        copy.gsub!(/--&gt;/, '-->')
        copy.gsub!(/<!--[\s\[\]]*-->/, '')
        copy.gsub!(/<!--.*?-->/m, '')
        copy.gsub!(/\n[ \t]+\n/, "\n")
        copy.gsub!(/\n{3,}/, "\n\n")
        copy.strip
      end

      def clean_up_html(html)
        copy = html.dup
        token = SecureRandom.hex(8)
        preserved = {}

        # Preserve <pre>, <textarea>, and <code> blocks FIRST so comments, entities,
        # and <script> examples inside code samples are never mutated.
        copy.gsub!(%r{<(pre|textarea|code)\b[^>]*>.*?</\1>}mi) do |block|
          key = "__READABILITY_JS_#{token}_#{preserved.size}__"
          preserved[key] = block
          key
        end

        copy.gsub!(/\\x3[Cc](?=!--)/, '<')
        copy.gsub!(/--&gt;/, '-->')
        # Safe linear pattern (avoids catastrophic backtracking on unclosed comments).
        copy.gsub!(/<!--[\s\[\]]*-->/, '')
        copy.gsub!(/<!--.*?-->/m, '')
        copy.gsub!(/\n[ \t]+\n/, "\n")
        copy.gsub!(/\n{3,}/, "\n\n")
        copy.gsub!(%r{(?:\\x3[Cc]|<)script\b[^>]*?(?:>|\\x3[Ee]|&gt;).*?(?:\\x3[Cc]|<)/script(?:>|\\x3[Ee]|&gt;)}im, '')

        # Only collapse whitespace adjacent to block-level tags, preserving inline spacing.
        copy.gsub!(%r{(</?(?:#{BLOCK_TAGS_PATTERN})\b[^>]*>)\s+}i, '\1')
        copy.gsub!(%r{\s+(</?(?:#{BLOCK_TAGS_PATTERN})\b[^>]*>)}i, '\1')
        copy.gsub!(/[ \t]{2,}/, ' ')

        unless preserved.empty?
          placeholder_regex = /__READABILITY_JS_#{Regexp.escape(token)}_\d+__/
          copy.gsub!(placeholder_regex) { |key| preserved.fetch(key, key) }
        end

        copy.strip
      end

      def beautify_html_and_text(result)
        html = result['content']
        fragment = Nokogiri::HTML::DocumentFragment.parse(html)
        title = result['title'].to_s.gsub(/\s+/, ' ').strip

        if result['image_url'].to_s.strip.empty?
          dom_image = extract_dom_image(fragment)
          result['image_url'] = dom_image if dom_image
        end

        first_heading = fragment.at_css('h1, h2')
        heading_matches_title = !title.empty? && fragment.css('h1, h2').any? do |heading|
          normalized = heading.text.gsub(/\s+/, ' ').strip
          normalized.casecmp?(title) || normalized.match?(/\b#{Regexp.escape(title)}\b/i)
        end
        chars_before_heading = first_heading ? text_length_before_node(fragment, first_heading) : nil
        needs_title = !title.empty? && (
          first_heading.nil? ||
          (chars_before_heading && chars_before_heading > 128 && !heading_matches_title)
        )

        if needs_title
          h1 = Nokogiri::XML::Node.new('h1', fragment.document)
          h1.content = title
          prepend_fragment_node(fragment, h1)

          if result['text_content'].is_a?(String) && !result['text_content'].start_with?(title)
            result['text_content'] = result['text_content'].empty? ? title : "#{title}\n\n#{result['text_content']}"
          end
        end

        image_url = result['image_url']
        if safe_image_url?(image_url) && fragment.css('img, picture').empty?
          p_node = Nokogiri::XML::Node.new('p', fragment.document)
          img_node = Nokogiri::XML::Node.new('img', fragment.document)
          img_node['src'] = image_url.strip
          p_node.add_child(img_node)

          if (h1_node = fragment.at_css('h1'))
            h1_node.add_next_sibling(p_node)
          else
            prepend_fragment_node(fragment, p_node)
          end
        end

        fragment.css('a').each do |link|
          sibling = link.next_sibling
          next unless sibling&.text? && sibling.content.match?(/\A[[:alnum:]]/)

          link.add_next_sibling(Nokogiri::XML::Text.new(' ', fragment.document))
        end

        result['content'] = fragment.to_html
        result
      end

      def text_length_before_node(root, target)
        count = 0
        root.traverse do |node|
          break if node == target

          count += node.text.length if node.text?
        end
        count
      end

      def prepend_fragment_node(fragment, node)
        if fragment.children.any?
          fragment.children.first.add_previous_sibling(node)
        else
          fragment.add_child(node)
        end
      end

      def beautify_markdown(result)
        mark_down = result['markdown_content'].dup
        title = result['title'].to_s.gsub(/\s+/, ' ').strip

        has_title_heading = mark_down.match?(/\A#\s+/) || (!title.empty? && mark_down.lines.any? do |line|
          line.match?(/\A#+\s+/) && line.match?(/\b#{Regexp.escape(title)}\b/i)
        end)
        if !title.empty? && !has_title_heading
          mark_down = "# #{title}\n\n#{mark_down}"
        end

        image_url = result['image_url']
        if safe_image_url?(image_url)
          prose = strip_markdown_code(mark_down)
          has_image = prose.match?(/!\[[^\]]*\]\([^)]*\)/) ||
                      prose.match?(/<img\b[^>]*>/i) ||
                      prose.match?(%r{<picture\b[^>]*>.*?</picture>}mi)
          unless has_image
            img_md = "![image](#{format_markdown_image_url(image_url)})\n\n"
            if mark_down.match?(/\A# .+?\n+/)
              mark_down = mark_down.sub(/\A# .+?\n+/) { |heading| "#{heading}#{img_md}" }
            else
              mark_down = "#{img_md}#{mark_down}"
            end
          end
        end

        result['markdown_content'] = fix_markdown_link_spacing(mark_down)
        result
      end

      def strip_markdown_code(markdown)
        fence_char = nil
        fence_len = 0
        markdown.lines.each_with_object(+'') do |line, out|
          if fence_char
            fence_char = nil if line.match?(/\A[ ]{0,3}#{Regexp.escape(fence_char)}{#{fence_len},}\s*\z/)
            next
          end

          if (match = line.match(/\A[ ]{0,3}(`{3,}|~{3,})/))
            fence_char = match[1][0]
            fence_len = match[1].length
            next
          end

          next if line.start_with?('    ', "\t")

          out << line.gsub(/(`+).*?\1/, '')
        end
      end

      def fix_markdown_link_spacing(markdown)
        fence_char = nil
        fence_len = 0
        markdown.lines.map do |line|
          if fence_char
            fence_char = nil if line.match?(/\A[ ]{0,3}#{Regexp.escape(fence_char)}{#{fence_len},}\s*\z/)
            next line
          end

          if (match = line.match(/\A[ ]{0,3}(`{3,}|~{3,})/))
            fence_char = match[1][0]
            fence_len = match[1].length
            next line
          end

          next line if line.start_with?('    ', "\t")

          fix_inline_code_safe_line(line)
        end.join
      end

      def fix_inline_code_safe_line(line)
        parts = line.split(/(`+[^`]*`+)/)
        parts.map.with_index do |part, idx|
          if idx.odd?
            part
          else
            part.gsub(/(?<!!)(\[[^\]]+\]\((?:[^)"']+|"[^"]*"|'[^']*')*\))(?=[[:alnum:]])/, '\1 ')
          end
        end.join
      end
    end
  end
end
