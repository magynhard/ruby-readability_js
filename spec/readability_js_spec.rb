# frozen_string_literal: true

require 'spec_helper'
require 'readability_js'

RSpec.describe ReadabilityJs do
  let(:examples_dir) { File.expand_path('examples', __dir__) }
  let(:example_files) { Dir.glob(File.join(examples_dir, '*.html')).sort }
  let(:micro_article) do
    '<html><head><title>Micro Title</title></head><body><article><h1>Micro Heading</h1><p>Hello world from ReadabilityJs.</p></article></body></html>'
  end

  describe 'metadata, encapsulation, and Nodo isolation' do
    it 'exposes version 0.1.0' do
      expect(ReadabilityJs::VERSION).to eq('0.1.0')
    end

    it 'keeps internal helper methods genuinely private' do
      expect(ReadabilityJs.methods(false)).not_to include(:normalize_result)
      expect(ReadabilityJs::Extended.methods(false)).not_to include(
        :pre_parser, :clean_up_and_enrich_result, :clean_up_html, :clean_up_text,
        :beautify_html_and_text, :beautify_markdown, :extract_meta_image, :extract_dom_image
      )
      expect(ReadabilityJs::Nodo.methods(false)).not_to include(
        :_validate_html!, :_validate_js_callback!, :_serialize_regex, :_validate_js_regex_source!, :_reraise_error
      )
    end

    it 'does not mutate global Nodo.modules_root or Nodo.logger' do
      expect(Nodo.modules_root).to eq('./node_modules')
      expect(Nodo.logger).not_to be_nil
    end
  end

  describe '.parse' do
    it 'returns normalized snake_case keys and preserves nil metadata fields' do
      result = described_class.parse(micro_article)

      expect(result).to be_a(Hash)
      expect(result['title']).to eq('Micro Title')
      expect(result['text_content']).to include('Hello world')
      expect(result).to include('content', 'length', 'excerpt', 'byline', 'site_name', 'published_time')
      expect(result).not_to have_key('textContent')
      expect(result).not_to have_key('siteName')
      expect(result).not_to have_key('publishedTime')
      expect(result['byline']).to be_nil
      expect(result['site_name']).to be_nil
      expect(result['published_time']).to be_nil
    end

    it 'returns nil cleanly for empty or unreadable HTML' do
      expect(described_class.parse('')).to be_nil
      expect(described_class.parse('<html><body></body></html>')).to be_nil
    end

    it 'parses all real news HTML fixtures without stdout noise' do
      expect(example_files.size).to be >= 15

      expect do
        example_files.each do |file|
          result = described_class.parse(File.read(file))
          expect(result).to be_a(Hash), "Expected Hash for #{File.basename(file)}"
          expect(result['title']).to be_a(String)
          expect(result['content']).to be_a(String)
          expect(result['text_content']).to be_a(String)
          expect(result['content']).not_to be_empty
          expect(result).not_to have_key('textContent')
        end
      end.not_to output.to_stdout
    end

    it 'resolves relative URLs when url: is supplied' do
      html = '<html><head><title>Links</title></head><body><article><p>Read more <a href="/post/42">here</a>.</p></article></body></html>'
      result = described_class.parse(html, url: 'https://example.com/news/')

      expect(result['content']).to include('https://example.com/post/42')
    end

    it 'does not strip article content between <style> literals inside <script> tags' do
      html = <<~HTML
        <html><head><title>Script Style</title></head><body>
          <script>var a = "<style>";</script>
          <article><p>Important article text that must survive parsing intact.</p></article>
          <script>var b = "</style>";</script>
        </body></html>
      HTML

      result = described_class.parse(html)
      expect(result).to be_a(Hash)
      expect(result['text_content']).to include('Important article text')
    end

    it 'works regardless of current working directory and supports trailing line comments in callbacks' do
      result = Dir.chdir(Dir.tmpdir) do
        described_class.parse(micro_article, serializer: "(el) => el.innerHTML // ok")
      end
      expect(result['content']).to include('Hello world')
    end

    it 'forwards allowed_video_regex (Regexp and String) and deprecated allow_video_regex without crashing' do
      html = <<~HTML
        <html><head><title>Video</title></head><body>
          <article>
            <p>Watch this interesting video report with plenty of context text around the embedded player so Readability extracts it properly.</p>
            <iframe src="https://video.example.org/embed/123" width="640" height="360"></iframe>
          </article>
        </body></html>
      HTML

      res_regexp = described_class.parse(html, allowed_video_regex: /video\.example\.org/i)
      res_string = described_class.parse(html, allowed_video_regex: 'video\\.example\\.org')
      res_alias = described_class.parse(html, allow_video_regex: /video\.example\.org/)

      expect(res_regexp['content']).to include('video.example.org')
      expect(res_string['content']).to include('video.example.org')
      expect(res_alias['content']).to include('video.example.org')
    end

    it 'forwards link_density_modifier, serializer, keep_classes, classes_to_preserve, char_threshold, disable_json_ld, max_elems_to_parse, and nb_top_candidates' do
      html = <<~HTML
        <html><head><title>Opts</title>
        <script type="application/ld+json">{"@context":"https://schema.org","@type":"NewsArticle","headline":"LD Title"}</script>
        </head><body>
          <article class="keep-me drop-me">
            <p class="keep-me drop-me">Alpha paragraph with enough words to qualify cleanly as readable article content.</p>
          </article>
        </body></html>
      HTML

      res_classes = described_class.parse(html, classes_to_preserve: ['keep-me'], disable_json_ld: true, link_density_modifier: 0.2, nb_top_candidates: 3, char_threshold: 20)
      expect(res_classes['content']).to include('keep-me')
      expect(res_classes['content']).not_to include('drop-me')
      expect(res_classes['title']).to eq('Opts')

      res_keep = described_class.parse(html, keep_classes: true)
      expect(res_keep['content']).to include('drop-me')

      res_serialized = described_class.parse(html, serializer: '(el) => el.textContent.trim()')
      expect(res_serialized['content']).not_to include('<p')
      expect(res_serialized['content']).to include('Alpha paragraph')

      expect do
        described_class.parse(html, max_elems_to_parse: 1)
      end.to raise_error(ReadabilityJs::Error, /Aborting parsing document/i)
    end
  end

  describe '.parse_extended' do
    it 'returns nil cleanly for empty or unreadable HTML' do
      expect(described_class.parse_extended('')).to be_nil
      expect(described_class.parse_extended('<html><body></body></html>')).to be_nil
    end

    it 'returns clean HTML fragments (no DOCTYPE/html wrapper), markdown, and preserves nil metadata' do
      result = described_class.parse_extended(micro_article)

      expect(result).to be_a(Hash)
      expect(result['content']).not_to include('<!DOCTYPE')
      expect(result['content']).not_to include('<html')
      expect(result['content']).not_to include('<body')
      expect(result['markdown_content']).to include('# Micro Title')
      expect(result['markdown_content']).to include('Hello world')
      expect(result['byline']).to be_nil
      expect(result['site_name']).to be_nil
      expect(result['published_time']).to be_nil
    end

    it 'removes elements matching custom blacklist_selectors before parsing' do
      html = <<~HTML
        <html><head><title>News</title></head><body>
          <article>
            <p>Main article body with useful content that should remain in the final output.</p>
            <div class="advertisement">Buy this widget right now!</div>
            <div id="sponsored">Sponsored promotional text.</div>
          </article>
        </body></html>
      HTML

      result = described_class.parse_extended(html, blacklist_selectors: ['.advertisement', '#sponsored'])
      expect(result['content']).to include('Main article body')
      expect(result['content']).not_to include('Buy this widget')
      expect(result['content']).not_to include('Sponsored promotional text')
    end

    it 'parses all real news HTML fixtures into clean fragments without tmp/ files or stdout noise' do
      expect do
        example_files.each do |file|
          result = described_class.parse_extended(File.read(file))
          expect(result).to be_a(Hash), "Expected Hash for #{File.basename(file)}"
          expect(result['content']).not_to match(/<!DOCTYPE|<html\b|<body\b/i)
          expect(result['markdown_content']).to be_a(String)
          expect(result['markdown_content']).not_to be_empty
          expect(result['text_content']).to be_a(String)
          expect(result['text_content']).not_to be_empty
        end
      end.not_to output.to_stdout
    end
  end

  describe '.is_probably_readerable and .probably_readerable?' do
    it 'recognizes valid news examples and short/golem.html' do
      example_files.each do |file|
        html = File.read(file)
        expect(described_class.is_probably_readerable(html)).to be(true)
        expect(described_class.probably_readerable?(html)).to be(true)
      end

      short_golem = File.read(File.join(examples_dir, 'short/golem.html'))
      expect(described_class.is_probably_readerable(short_golem)).to be(true)
      expect(described_class.is_probably_readerable(short_golem, min_content_length: 100_000, min_score: 100)).to be(false)
    end

    it 'respects min_content_length and min_score thresholds' do
      expect(described_class.is_probably_readerable(micro_article, min_content_length: 10, min_score: 5)).to be(true)
      expect(described_class.is_probably_readerable(micro_article, min_content_length: 1000, min_score: 5)).to be(false)
      expect(described_class.is_probably_readerable(micro_article, min_content_length: 10, min_score: 95)).to be(false)
    end

    it 'supports visibility_checker and preserves <style> tags for getComputedStyle' do
      styled_html = <<~HTML
        <html>
          <head>
            <style>.hidden-content { display: none; }</style>
          </head>
          <body>
            <article class="hidden-content">
              <p class="hidden-content">This long paragraph is hidden via CSS display none inside a style block and should be skipped when visibility checker inspects computed style.</p>
            </article>
          </body>
        </html>
      HTML

      hide_all = '(node) => false'
      computed_style_checker = <<~JS
        (node) => {
          const style = node.ownerDocument.defaultView.getComputedStyle(node);
          return Boolean(style && style.display !== 'none');
        }
      JS

      expect(described_class.is_probably_readerable(micro_article, min_content_length: 10, min_score: 5, visibility_checker: hide_all)).to be(false)
      expect(described_class.is_probably_readerable(styled_html, min_content_length: 20, min_score: 5, visibility_checker: computed_style_checker)).to be(false)
    end

    it 'parses short/golem.html with both parse and parse_extended' do
      short_golem = File.read(File.join(examples_dir, 'short/golem.html'))
      expect(described_class.parse(short_golem)).to be_a(Hash)
      ext = described_class.parse_extended(short_golem)
      expect(ext).to be_a(Hash)
      expect(ext['content']).not_to match(/<!DOCTYPE|<html\b|<body\b/i)
    end
  end

  describe 'validation and error handling' do
    it 'raises ArgumentError for invalid html, conflicting/unsupported regexes, invalid callback types, and bad CSS selectors' do
      expect { described_class.parse(nil) }.to raise_error(ArgumentError)
      expect { described_class.parse(123) }.to raise_error(ArgumentError)
      expect { described_class.parse_extended(nil) }.to raise_error(ArgumentError)
      expect { described_class.is_probably_readerable(nil) }.to raise_error(ArgumentError)
      expect { described_class.parse(micro_article, allowed_video_regex: /a/, allow_video_regex: /b/) }.to raise_error(ArgumentError)
      expect { described_class.parse(micro_article, allowed_video_regex: 123) }.to raise_error(ArgumentError)
      expect { described_class.parse(micro_article, allowed_video_regex: /video # comment/x) }.to raise_error(ArgumentError, /EXTENDED/)
      expect { described_class.parse(micro_article, allowed_video_regex: /\Avideo/) }.to raise_error(ArgumentError, /anchors/)
      expect { described_class.parse(micro_article, serializer: 123) }.to raise_error(ArgumentError)
      expect { described_class.is_probably_readerable(micro_article, visibility_checker: 123) }.to raise_error(ArgumentError)
      expect { described_class.parse_extended(micro_article, blacklist_selectors: 123) }.to raise_error(ArgumentError)
      expect { described_class.parse_extended(micro_article, blacklist_selectors: 'div[[[') }.to raise_error(ArgumentError, /CSS selector/)
    end

    it 'raises ReadabilityJs::Error when JS callbacks have syntax errors or do not evaluate to functions' do
      expect { described_class.parse(micro_article, serializer: '42') }.to raise_error(ReadabilityJs::Error, /function/i)
      expect { described_class.parse(micro_article, serializer: '(() => {') }.to raise_error(ReadabilityJs::Error)
      expect { described_class.is_probably_readerable(micro_article, visibility_checker: '"nope"') }.to raise_error(ReadabilityJs::Error, /function/i)
    end
  end
end
