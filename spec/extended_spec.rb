# frozen_string_literal: true

require 'spec_helper'
require 'timeout'
require 'readability_js'

RSpec.describe ReadabilityJs::Extended do
  describe 'DEFAULT_SELECTOR_BLACKLIST' do
    it 'is frozen along with its elements' do
      expect(described_class::DEFAULT_SELECTOR_BLACKLIST).to be_frozen
      expect(described_class::DEFAULT_SELECTOR_BLACKLIST).to all(be_frozen)
    end
  end

  describe '.after_cleanup' do
    it 'returns nil when result is nil' do
      expect(described_class.after_cleanup(nil, '<html></html>')).to be_nil
    end

    it 'preserves nil metadata fields and avoids corrupting > comparisons in plain text' do
      result = {
        'title' => 'Math',
        'content' => '<p>Check that a &gt; b holds.</p>',
        'text_content' => 'Check that a > b holds.',
        'excerpt' => 'a > b',
        'byline' => nil,
        'site_name' => nil
      }

      cleaned = described_class.after_cleanup(result, '<html></html>')
      expect(cleaned['byline']).to be_nil
      expect(cleaned['site_name']).to be_nil
      expect(cleaned['text_content']).to include('a > b')
      expect(cleaned['excerpt']).to eq('a > b')
    end

    it 'returns an HTML fragment without DOCTYPE/html/body and escapes title safely' do
      result = {
        'title' => 'Hello <script>alert(1)</script>',
        'content' => '<p>Paragraph mentioning h1 in plain text.</p>',
        'text_content' => 'Paragraph mentioning h1 in plain text.',
        'image_url' => 'https://example.com/a.jpg'
      }

      cleaned = described_class.after_cleanup(result, '<html></html>')
      expect(cleaned['content']).not_to match(/<!DOCTYPE|<html\b|<body\b/i)
      expect(cleaned['content']).to include('&lt;script&gt;alert(1)&lt;/script&gt;')
      expect(cleaned['content']).not_to include('<script>alert(1)</script>')
      img_el = Nokogiri::HTML::DocumentFragment.parse(cleaned['content']).at_css('img')
      expect(img_el['src']).to eq('https://example.com/a.jpg')
    end

    it 'preserves whitespace between and after inline HTML tags' do
      result = {
        'title' => 'Spacing',
        'content' => '<p><em>hello</em> <strong>world</strong> and <b>bold</b> text.</p>',
        'text_content' => 'hello world and bold text.'
      }

      cleaned = described_class.after_cleanup(result, '<html></html>')
      expect(cleaned['content']).to include('<em>hello</em> <strong>world</strong> and <b>bold</b> text.')
      expect(cleaned['markdown_content']).to include('_hello_ **world** and **bold** text.')
    end

    it 'preserves comments, scripts, entities, and literal \\n inside code blocks and prevents placeholder collisions' do
      result = {
        'title' => 'Code',
        'content' => '<p>__PRESERVE_BLOCK_PRE_0_0__</p><p>Use regex /foo\\nbar/.</p><pre><code>&lt;!-- keep --&gt; <script>alert(1)</script> gsub(/a/, "\\1 \\&amp; \\n")</code></pre>',
        'text_content' => 'Code sample.'
      }

      cleaned = described_class.after_cleanup(result, '<html></html>')
      expect(cleaned['content']).to include('__PRESERVE_BLOCK_PRE_0_0__')
      expect(cleaned['content']).to include('/foo\\nbar/')
      expect(cleaned['content']).to include('<script>alert(1)</script>')
      expect(cleaned['content']).to include('&lt;!-- keep --&gt;')
      expect(cleaned['content']).to include('\1')
    end

    it 'handles nil title and nil text_content cleanly' do
      result = { 'title' => nil, 'content' => '<p>Body</p>', 'text_content' => nil }
      cleaned = described_class.after_cleanup(result, '<html></html>')

      expect(cleaned['title']).to be_nil
      expect(cleaned['text_content']).to be_nil
      expect(cleaned['markdown_content']).to include('Body')
    end

    it 'completes quickly on pathological unclosed comments (ReDoS safety)' do
      evil = "<!--#{'[' * 50_000}"
      result = { 'title' => 'Test', 'content' => "<p>Start</p>#{evil}<p>End</p>", 'text_content' => 'Start End' }

      cleaned = Timeout.timeout(2) { described_class.after_cleanup(result, '<html></html>') }
      expect(cleaned['content']).to include('Start')
    end

    it 'extracts og:image / twitter:image meta tags and rejects unsafe image URLs' do
      og_html = '<html><head><meta property="og:image" content="https://cdn.example.com/lead.jpg"></head></html>'
      tw_html = '<html><head><meta name="twitter:image" content="https://cdn.example.com/tw.jpg"></head></html>'
      js_html = "<html><head><meta property=\"og:image\" content=\"  Java\nScript:alert(1)\"></head></html>"

      base = { 'title' => 'Pic', 'content' => '<p>No inline image.</p>', 'text_content' => 'No inline image.' }

      expect(described_class.after_cleanup(base, og_html)['image_url']).to eq('https://cdn.example.com/lead.jpg')
      expect(described_class.after_cleanup(base, tw_html)['image_url']).to eq('https://cdn.example.com/tw.jpg')
      expect(described_class.after_cleanup(base, js_html)['image_url']).to be_nil

      %w[
        &#106;avascript:alert(1)
        ftp://example.com/a.jpg
        //evil.example.com/t.png
        vbscript:msgbox(1)
        data:image/svg+xml,<svg/>
      ].each do |unsafe|
        res = described_class.after_cleanup(base.merge('image_url' => unsafe), '<html></html>')
        expect(res['markdown_content']).not_to include('![image]')
      end

      paren_res = described_class.after_cleanup(base.merge('image_url' => 'https://example.com/Foo_(bar).jpg'), '<html></html>')
      expect(paren_res['markdown_content']).to include('https://example.com/Foo_(bar).jpg')
      expect(described_class.send(:format_markdown_image_url, 'https://example.com/Foo_(bar).jpg')).to eq('https://example.com/Foo_%28bar%29.jpg')
    end

    it 'extracts fallback image from DOM outside pre/code (including extensionless URLs)' do
      result = {
        'title' => 'Inline',
        'content' => '<pre><code>![fake](https://evil.example/fake.png)</code></pre><p>Look <img src="https://cdn.example.com/image?id=123&amp;format=webp" alt="Photo"></p>',
        'text_content' => 'Look'
      }

      cleaned = described_class.after_cleanup(result, '<html></html>')
      expect(cleaned['image_url']).to eq('https://cdn.example.com/image?id=123&format=webp')
    end

    it 'adds h1 when title only appears as substring in body prose' do
      lead = 'Introductory context text. ' * 8
      result = {
        'title' => 'cat',
        'content' => "<p>#{lead}</p><h2>Education Trends</h2><p>Reading about education today.</p>",
        'text_content' => "#{lead}Education Trends Reading about education today."
      }

      cleaned = described_class.after_cleanup(result, '<html></html>')
      expect(cleaned['content']).to include('<h1>cat</h1>')
      expect(cleaned['markdown_content']).to start_with('# cat')
    end

    it 'fixes spacing after inline markdown links without altering images, indented/tilde code blocks, or inline code spans' do
      result = {
        'title' => 'Links',
        'content' => '<p><a href="https://example.com">Example</a>text</p><p><img src="https://example.com/a.png" alt="a">caption</p><p><code>[i](https://x)j</code></p><pre><code>[a](https://x)b</code></pre>',
        'text_content' => 'Example text'
      }

      cleaned = described_class.after_cleanup(result, '<html></html>')
      expect(cleaned['markdown_content']).to include('[Example](https://example.com) text')
      expect(cleaned['markdown_content']).to include('![a](https://example.com/a.png)')
      expect(cleaned['markdown_content']).to include('`[i](https://x)j`')
      expect(cleaned['markdown_content']).to include('[a](https://x)b')
    end
  end
end
