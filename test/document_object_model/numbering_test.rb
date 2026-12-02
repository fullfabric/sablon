require "test_helper"

class NumberingTest < Sablon::TestCase
  W = 'xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main"'.freeze

  def test_copies_the_template_definition_for_the_style
    numbering = numbering_for(<<-XML)
      <w:abstractNum w:abstractNumId="0"><w:nsid w:val="1A2B3C4D"/><w:lvl w:ilvl="0"><w:pStyle w:val="ListBullet"/><w:lvlText w:val="*"/></w:lvl></w:abstractNum>
      <w:num w:numId="1"><w:abstractNumId w:val="0"/></w:num>
    XML

    definition = numbering.add_list_definition('ListBullet')

    assert_equal 'ListBullet', definition.style
    added = abstract_num(definition.abstract_id)
    assert_equal '*', added.at_xpath('./w:lvl/w:lvlText/@w:val').value
    assert_nil added.at_xpath('./w:nsid')
  end

  def test_uses_a_bullet_list_when_the_template_has_no_definition_for_list_bullet
    numbering = numbering_for(toolbar_list)

    definition = numbering.add_list_definition('ListBullet')

    assert_equal [2, 1, 'ListBullet'], [definition.numid, definition.abstract_id, definition.style]
    levels = abstract_num(1).xpath('./w:lvl')
    assert_equal (0..8).map(&:to_s), levels.map { |lvl| lvl['w:ilvl'] }
    assert_equal ['bullet'], levels.map { |lvl| lvl.at_xpath('./w:numFmt/@w:val').value }.uniq
    assert_equal %w[• ◦ ▪ • ◦ ▪ • ◦ ▪], levels.map { |lvl| lvl.at_xpath('./w:lvlText/@w:val').value }
    assert_equal %w[720 1440 2160], levels.first(3).map { |lvl| lvl.at_xpath('./w:pPr/w:ind/@w:left').value }
    assert_equal '1', num(2).at_xpath('./w:abstractNumId/@w:val').value
  end

  def test_uses_a_numbered_list_when_the_template_has_no_definition_for_list_number
    numbering = numbering_for(toolbar_list)

    definition = numbering.add_list_definition('ListNumber')

    levels = abstract_num(definition.abstract_id).xpath('./w:lvl')
    assert_equal %w[decimal lowerLetter lowerRoman], levels.first(3).map { |lvl| lvl.at_xpath('./w:numFmt/@w:val').value }
    assert_equal %w[%1. %2. %3.], levels.first(3).map { |lvl| lvl.at_xpath('./w:lvlText/@w:val').value }
  end

  def test_keeps_definitions_before_numbering_instances
    numbering = numbering_for(toolbar_list)

    numbering.add_list_definition('ListBullet')
    numbering.add_list_definition('ListNumber')

    assert_equal %w[abstractNum abstractNum abstractNum num num num], element_names
    assert_equal %w[0 1 2], @xml.xpath('//w:abstractNum/@w:abstractNumId').map(&:value)
    assert_equal %w[1 2 3], @xml.xpath('//w:num/@w:numId').map(&:value)
  end

  def test_adds_the_first_definitions_to_a_numbering_part_without_lists
    numbering = numbering_for('<w:numIdMacAtCleanup w:val="0"/>')

    definition = numbering.add_list_definition('ListBullet')

    assert_equal [1, 1], [definition.numid, definition.abstract_id]
    assert_equal %w[abstractNum num numIdMacAtCleanup], element_names
  end

  def test_adds_the_first_definitions_to_an_empty_numbering_part
    numbering = numbering_for('')

    numbering.add_list_definition('ListNumber')

    assert_equal %w[abstractNum num], element_names
  end

  def test_gives_the_list_the_paragraph_style_it_is_told
    numbering = numbering_for(toolbar_list)

    definition = numbering.add_list_definition('ListBullet', nil)

    assert_nil definition.style
    assert_equal 'bullet', abstract_num(definition.abstract_id).at_xpath('./w:lvl/w:numFmt/@w:val').value
  end

  def test_raises_for_a_style_with_no_definition_and_no_default
    numbering = numbering_for(toolbar_list)

    e = assert_raises(ArgumentError) { numbering.add_list_definition('MyList') }
    assert_equal "Could not find w:abstractNum definition for style: 'MyList'", e.message
  end

  def test_creates_the_numbering_part_when_the_template_has_none
    model = model_for(File.expand_path('../../fixtures/image_template.docx', __FILE__))
    assert_nil model['word/numbering.xml']

    first = model.add_list_definition('ListBullet')
    second = model.add_list_definition('ListNumber')

    assert_equal [1, 2], [first.numid, second.numid]
    # LibreOffice drops the numbering of a paragraph whose style the template does not define
    assert_equal [nil, nil], [first.style, second.style]
    assert_equal %w[abstractNum abstractNum num num], element_names(model.zip_contents['word/numbering.xml'])
    rels = model.zip_contents['word/_rels/document.xml.rels']
    numbering_rels = rels.css('Relationship[Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/numbering"]')
    assert_equal ['numbering.xml'], numbering_rels.map { |rel| rel['Target'] }
    ids = rels.css('Relationship').map { |rel| rel['Id'] }
    assert_equal ids.uniq, ids
    overrides = model.zip_contents['[Content_Types].xml'].css('Override[PartName="/word/numbering.xml"]')
    assert_equal ['application/vnd.openxmlformats-officedocument.wordprocessingml.numbering+xml'],
                 overrides.map { |override| override['ContentType'] }
  end

  def test_keeps_the_paragraph_style_the_template_defines
    model = model_for(File.expand_path('../../fixtures/image_template.docx', __FILE__))
    styles = model.zip_contents['word/styles.xml']
    styles.root << %(<w:style w:type="paragraph" w:styleId="ListBullet"><w:name w:val="List Bullet"/></w:style>)

    definition = model.add_list_definition('ListBullet')

    assert_equal 'ListBullet', definition.style
  end

  private

  # A list added with Word's toolbar button: its definition is tied to no paragraph style.
  def toolbar_list
    <<-XML
      <w:abstractNum w:abstractNumId="0"><w:lvl w:ilvl="0"><w:numFmt w:val="bullet"/></w:lvl></w:abstractNum>
      <w:num w:numId="1"><w:abstractNumId w:val="0"/></w:num>
    XML
  end

  def numbering_for(content)
    @xml = Nokogiri::XML("<w:numbering #{W}>#{content.gsub(/>\s+</, '><').strip}</w:numbering>")
    Sablon::DOM::Numbering.new(@xml)
  end

  def model_for(path)
    Zip::File.open(path) { |zip| Sablon::DOM::Model.new(zip) }
  end

  def abstract_num(id)
    @xml.at_xpath("//w:abstractNum[@w:abstractNumId='#{id}']")
  end

  def num(id)
    @xml.at_xpath("//w:num[@w:numId='#{id}']")
  end

  def element_names(xml = @xml)
    xml.root.element_children.map(&:name)
  end
end
