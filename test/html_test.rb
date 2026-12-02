# -*- coding: utf-8 -*-
require "test_helper"
require "support/html_snippets"

class SablonHTMLTest < Sablon::TestCase
  include HTMLSnippets

  def setup
    super
    @base_path = Pathname.new(File.expand_path("../", __FILE__))

    @sample_path = @base_path + "fixtures/html_sample.docx"
  end

  def test_generate_document_from_template_with_styles_and_html
    template_path = @base_path + "fixtures/insertion_template.docx"
    output_path = @base_path + "sandbox/html.docx"
    template = Sablon.template template_path
    context = {
      'html:content' => content,
      inline_content: {
        'html:should' => '<b><span style="color: #123456">should</span></b>',
        'html:github' => '<a href="http://www.github.com" style="color: #0000FF">GitHub</a>',
        'html:google' => '<a href="https://www.google.com.eg/?gfe_rd=cr&dcr=0&amp;ei=mSKcWqXgIIKZX9zomrAL" style="color: #0000FF">Google</a>'
      }
    }
    template.render_to_file output_path, context
    #
    assert_docx_equal @sample_path, output_path
  end

  def test_generate_document_from_template_without_styles_and_html
    template_path = @base_path + "fixtures/insertion_template_no_styles.docx"
    output_path = @base_path + "sandbox/html_no_styles.docx"
    template = Sablon.template template_path
    context = { 'html:content' => content }

    template.render_to_file output_path, context

    document, numbering = Zip::File.open(output_path) do |zip|
      %w[word/document.xml word/numbering.xml].map { |name| Nokogiri::XML(zip.read(name)) }
    end
    list_num_ids = document.xpath('//w:p/w:pPr/w:numPr/w:numId/@w:val').map(&:value).uniq
    refute_empty list_num_ids
    assert_empty document.xpath('//w:p/w:pPr[w:numPr]/w:pStyle')
    list_num_ids.each do |num_id|
      abstract_id = numbering.at_xpath("//w:num[@w:numId='#{num_id}']/w:abstractNumId/@w:val").value
      assert numbering.at_xpath("//w:abstractNum[@w:abstractNumId='#{abstract_id}']/w:lvl")
    end
  end

  private

  def content
    html_str = snippet('html_test_content')
    # combine all white space
    html_str = html_str.gsub(/\s+/, ' ')
    # clear any white space between block level tags and other content
    html_str.gsub(%r{\s*<(/?(?:h\d|div|p|br|ul|ol|li).*?)>\s*}, '<\1>')
  end
end
