module Asciidoctor
  # Reserved option keys that are not attribute overrides.
  RESERVED_OPTION_KEYS = Set{
    "standalone", "backend", "doctype", "safe", "sourcemap",
    "attributes", "docfile", "docdir", "docname",
  }

  # Public: Parse the AsciiDoc source input into a Document.
  #
  # Accepts input as a String.
  #
  # source  - the AsciiDoc source as a String
  # options - a Hash of options to control processing (default: {})
  #
  # Returns the Document
  def self.load(source : String, options : Hash(String, String) = {} of String => String) : Document
    # Parse the "attributes" option string if present
    attrs_from_option = {} of String => String
    if (attrs_str = options["attributes"]?) && !attrs_str.empty?
      attrs_str.split(",").each do |entry|
        key, _, val = entry.partition("=")
        attrs_from_option[key.strip] = val.strip
      end
    end

    # Collect all non-reserved options as attribute overrides
    api_attrs = {} of String => String
    options.each do |k, v|
      api_attrs[k] = v unless RESERVED_OPTION_KEYS.includes?(k)
    end
    attrs_from_option.each { |k, v| api_attrs[k] = v }

    # Extract backend and doctype, stripping soft modifier @ if present
    raw_backend = options.fetch("backend", "html5")
    backend = raw_backend.ends_with?('@') ? raw_backend[0...-1] : raw_backend
    raw_doctype = options.fetch("doctype", "article")
    doctype = raw_doctype.ends_with?('@') ? raw_doctype[0...-1] : raw_doctype
    standalone = options.has_key?("standalone") ? options["standalone"] != "false" : false
    safe_mode_str = options.fetch("safe", "unsafe")
    safe_mode = SafeMode.value_for_name(safe_mode_str) || SafeMode::UNSAFE
    sourcemap = options.has_key?("sourcemap") && options["sourcemap"] != "false"

    doc = Document.new(
      backend: backend,
      doctype: doctype,
      safe: safe_mode,
      sourcemap: sourcemap
    )

    # Initialize backend and doctype attributes
    doc.update_backend_attributes(backend, init: true)
    doc.update_doctype_attributes(doctype) if doctype != doc.doctype

    doc.attributes["standalone"] = "" if standalone

    # Set docfile/docdir/docname if provided
    if (docfile = options["docfile"]?)
      doc.attributes["docfile"] = docfile
    end
    if (docdir = options["docdir"]?)
      doc.attributes["docdir"] = docdir
    end
    if (docname = options["docname"]?)
      doc.attributes["docname"] = docname
    end

    # Apply API attribute overrides (locked unless soft modifier @ is used)
    doc.set_attribute_overrides(api_attrs)

    # Lock backend and doctype if they were hard-set (no @ modifier)
    unless raw_backend.ends_with?('@')
      doc.attribute_overrides["backend"] = backend
    end
    unless raw_doctype.ends_with?('@')
      doc.attribute_overrides["doctype"] = doctype
    end

    # Assign converter based on backend
    doc.converter = doc.create_converter(backend)

    # Parse the document
    reader = Reader.new(source)
    Parser.parse(reader, doc)

    # Initialize syntax highlighter based on document attributes
    doc.init_syntax_highlighter

    doc
  end

  # Public: Parse the AsciiDoc source input into a Document and convert it
  # to the specified backend format.
  #
  # source  - the AsciiDoc source as a String
  # options - a Hash of options to control processing (default: {})
  #
  # Returns the converted String
  def self.convert(source : String, options : Hash(String, String) = {} of String => String) : String
    doc = load(source, options)
    converter = doc.converter || create_converter(doc.backend)
    converter.convert(doc)
  end

  # Public: Parse the contents of the AsciiDoc source file into a Document.
  #
  # filename - the String AsciiDoc source filename
  # options  - a Hash of options to control processing (default: {})
  #
  # Returns the Document
  def self.load_file(filename : String, options : Hash(String, String) = {} of String => String) : Document
    source = File.read(filename)
    options["docfile"] = File.expand_path(filename)
    options["docdir"] = File.dirname(File.expand_path(filename))
    options["docname"] = File.basename(filename, File.extname(filename))
    load(source, options)
  end

  # Public: Parse the contents of the AsciiDoc source file and convert it
  # to the specified backend format.
  #
  # filename - the String AsciiDoc source filename
  # options  - a Hash of options to control processing (default: {})
  #
  # Returns the converted String
  def self.convert_file(filename : String, options : Hash(String, String) = {} of String => String) : String
    doc = load_file(filename, options)
    converter = doc.converter || create_converter(doc.backend)
    converter.convert(doc)
  end

  # Create a converter for the given backend
  protected def self.create_converter(backend : String) : Converter::Base
    case backend
    when "html5", "html", "xhtml5", "xhtml"
      Converter::Html5Converter.new(backend)
    when "docbook5", "docbook", "docbook45"
      Converter::DocBook5Converter.new(backend)
    when "manpage"
      Converter::ManPageConverter.new(backend)
    else
      Converter::Html5Converter.new("html5")
    end
  end
end
