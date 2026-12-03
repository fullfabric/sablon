require 'sablon/document_object_model/file_handler'

module Sablon
  module DOM
    # Manages the creation of new list definitions
    class Numbering < FileHandler
      Definition = Struct.new(:numid, :abstract_id, :style)

      PART_NAME = 'word/numbering.xml'.freeze
      CONTENT_TYPE = 'application/vnd.openxmlformats-officedocument.wordprocessingml.numbering+xml'.freeze
      RELATIONSHIP_TYPE = 'http://schemas.openxmlformats.org/officeDocument/2006/relationships/numbering'.freeze

      # The levels of the lists used for a style the template has no definition for, as [numFmt, lvlText] pairs
      # that repeat down the nine levels; %N is the level's number.
      DEFAULT_LEVELS = {
        'ListBullet' => [%w[bullet •], %w[bullet ◦], %w[bullet ▪]],
        'ListNumber' => [%w[decimal %N.], %w[lowerLetter %N.], %w[lowerRoman %N.]]
      }.freeze

      # extends the Model class using instance eval with a block argument
      def self.extend_model(model_klass, &block)
        super do
          #
          # adds a list definition to the numbering.xml file, creating the
          # file first when the template has none. The list's items take the
          # style only when the template defines it: LibreOffice drops the
          # numbering of a paragraph whose style the template does not define.
          define_method(:add_list_definition) do |style|
            unless @dom[PART_NAME]
              create_entry_if_not_exist(PART_NAME, Numbering.file_template)
              rels_name = Relationships.rels_entry_name_for('word/document.xml')
              create_entry_if_not_exist(rels_name, Relationships.file_template)
              @dom[rels_name].add_relationship(Type: RELATIONSHIP_TYPE, Target: 'numbering.xml')
              @dom['[Content_Types].xml'].add_override("/#{PART_NAME}", CONTENT_TYPE)
            end
            styles = @zip_contents['word/styles.xml']
            defined = styles && styles.at_xpath("//w:style[@w:styleId='#{style}']")
            @dom[PART_NAME].add_list_definition(style, defined ? style : nil)
          end
        end
      end

      def self.file_template
        <<-XML.gsub(/^\s+|\n/, '')
          <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
          <w:numbering xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main"/>
        XML
      end

      # Sets up the class to add new list definitions to the number.xml
      # file
      def initialize(xml_node)
        super
        #
        @numbering = xml_node.root
        #
        @max_numid = max_attribute_value('//w:num', 'w:numId')
        #
        selector = '//w:abstractNum'
        @max_abstract_id = max_attribute_value(selector, 'w:abstractNumId')
      end

      # adds a new list definition for the style, a copy of the template's or
      # else the default one, and returns it with the paragraph style its
      # items take (nil for none)
      def add_list_definition(style, paragraph_style = style)
        abstract_num = find_abstract_definition(style) || default_abstract_definition(style)
        definition = create_definition(paragraph_style)
        #
        # update numbering file with new definitions, in the order the
        # schema gives the children of w:numbering
        insert(abstract_tag(abstract_num, definition), 'w:abstractNum', %w[w:num w:numIdMacAtCleanup])
        insert(definition_tag(definition), 'w:num', %w[w:numIdMacAtCleanup])
        #
        definition
      end

      private

      # Adds a node after the last child of its kind or, when there is none,
      # before the first child of a kind that follows it.
      def insert(node, kind, following_kinds)
        if (last = @numbering.xpath("./#{kind}").last)
          last.add_next_sibling(node)
        elsif (following = @numbering.at_xpath(following_kinds.map { |k| "./#{k}" }.join(' | ')))
          following.add_previous_sibling(node)
        else
          @numbering.add_child(node)
        end
      end

      # Finds the maximum value of an attribute by converting it to an
      # integer. Non numeric portions of values are ignored.
      def max_attribute_value(selector, attr_name)
        super(@numbering, selector, attr_name)
      end

      # Creates a new list definition tag to define a list
      def definition_tag(definition)
        <<-XML.gsub(/^\s+|\n/, '')
          <w:num w:numId="#{definition.numid}">
            <w:abstractNumId w:val="#{definition.abstract_id}" />
          </w:num>
        XML
      end

      # Turns a copy of an abstract numbering definition into the one of a
      # new list
      def abstract_tag(abstract_num, definition)
        abstract_num['w:abstractNumId'] = definition.abstract_id
        abstract_num.xpath('./w:nsid').each(&:remove)
        #
        abstract_num
      end

      # Locates and copies the first abstract numbering definition with
      # the expected style, if any
      def find_abstract_definition(style)
        path = "//w:abstractNum[descendant-or-self::*[w:pStyle[@w:val='#{style}']]]"
        abstract_num = @numbering.at_xpath(path)
        abstract_num && abstract_num.dup
      end

      # Builds the abstract numbering definition of the default list for the
      # style. If the style has no default an error is raised.
      def default_abstract_definition(style)
        unless (levels = DEFAULT_LEVELS[style])
          msg = "Could not find w:abstractNum definition for style: '#{style}'"
          raise ArgumentError, msg
        end
        #
        lvls = (0..8).map do |ilvl|
          format, text = levels[ilvl % levels.size]
          <<-XML
            <w:lvl w:ilvl="#{ilvl}">
              <w:start w:val="1"/>
              <w:numFmt w:val="#{format}"/>
              <w:lvlText w:val="#{text.sub('%N', "%#{ilvl + 1}")}"/>
              <w:lvlJc w:val="left"/>
              <w:pPr><w:ind w:left="#{720 * (ilvl + 1)}" w:hanging="360"/></w:pPr>
            </w:lvl>
          XML
        end
        xml = <<-XML.gsub(/^\s+|\n/, '')
          <w:abstractNum>
            <w:multiLevelType w:val="hybridMultilevel"/>
            #{lvls.join}
          </w:abstractNum>
        XML
        @numbering.fragment(xml).children.first
      end

      # Creates a new instance of the Definition struct, after incrementing
      # the max id values
      def create_definition(style)
        @max_numid += 1
        @max_abstract_id += 1
        Definition.new(@max_numid, @max_abstract_id, style)
      end
    end
  end
end
