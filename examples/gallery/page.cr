require "../support/native"

class Gallery < CUI::View
  # A page keeps its own state, and shares some with the *gallery*.
  abstract class Page < CUI::View
    # The modifier of the usual shortcuts: Command on macOS, Ctrl elsewhere.
    PRIMARY      = {% if flag?(:darwin) %} LibCUI::Mod::Super.value {% else %} LibCUI::Mod::Ctrl.value {% end %}
    PRIMARY_NAME = {{ flag?(:darwin) ? "Cmd" : "Ctrl" }}

    # Names the page in the list, with its icon.
    macro title(name, icon)
      def name : String
        {{ name }}
      end

      def icon : CUI::Icon
        CUI::Icon::{{ icon.id.stringify.camelcase.id }}
      end
    end

    abstract def name : String
    abstract def icon : CUI::Icon

    # Names the parts of a chart.
    def self.parts(values : Hash(String, _)) : Array(LibCUI::VizItem)
      values.map { |label, value| native VizItem.new(label: label, value: value) }
    end

    def self.date(year, month, day) : LibCUI::Date
      LibCUI::Date.new(year: year, month: month, day: day)
    end

    def self.date(time : Time) : LibCUI::Date
      date(time.year, time.month, time.day)
    end

    def self.pair(key : String, value : String, *, enabled : Bool = true, secret : Bool = false) : LibCUI::KvPair
      LibCUI::KvPair.new(key: chars(key, StaticArray(UInt8, 64)), value: chars(value, StaticArray(UInt8, 256)), enabled: enabled, secret: secret)
    end

    # Copies text to a character array of the given type.
    def self.chars(text : String, type : T.class) : T forall T
      chars = T.new(0_u8)
      text.to_slice.copy_to(chars.to_slice)
      chars
    end

    # A component for the command palette, and the *section* that shows it. It is
    # at the top of the page without one.
    record Component, name : String, section : String? = nil

    private getter gallery : Gallery

    def initialize(@gallery)
    end

    # A title with the names of its components, or a call of another method, in
    # the source of a page.
    private CALL = /(?<![.\w])(?:(?:section|heading|landmark)\(ui, "(.*?)"(?:.*?components: \[(.*?)\])?|(\w+)\(ui\b)/

    # What the page shows, from top to bottom. This reads the titles and
    # *components* that `#render`, and the methods it calls, pass to `#section`,
    # `#heading` and `#landmark`, so both have to be literals.
    def components : Array(Component)
      found = [] of Component
      collect("render", sources, found)
      found
    end

    private def collect(method, sources, found) : Nil
      return unless source = sources.delete(method) # Once, however often it is called.
      source.scan(CALL) do |call|
        title, names, other = call[1]?, call[2]?, call[3]?
        if other
          collect(other, sources, found)
        elsif names
          names.scan(/"(.*?)"/) { |name| found << Component.new(name[1], title) }
        elsif title
          found << Component.new(title, title)
        end
      end
    end

    # The source of the page's methods by their name.
    private def sources : Hash(String, String)
      sources = {} of String => String
      {% for method in @type.methods %}
        {% body = method.body.stringify
           method.raise "the title of a section has to be a literal" if !@type.abstract? && body =~ /\b(?:section|heading|landmark)\(ui, [^"]/ %}
        sources[{{ method.name.stringify }}] = {{ body }}
      {% end %}
      sources
    end

    # Starts a part of the page. It has more room above than below, so that it
    # reads as the start of what follows.
    #
    # The command palette lists it by its *title*, or by the names of the
    # *components* in it.
    private def section(ui, title, description = nil, *, components = nil)
      ui.column(gap: 4, pad_top: 18) do
        heading(ui, title, components: components)
        ui.secondary(description) if description
      end
    end

    # A title that the command palette can scroll to. See `#section`.
    private def heading(ui, title, *, components = nil)
      ui.column(id: landmark(ui, title)) { ui.heading(title, 4) }
    end

    # The id for a container without a title that the command palette can scroll
    # to. See `#section`.
    private def landmark(ui, name, *, components = nil) : String
      id = "section-#{name}"
      gallery.target_area = ui.rect(id) if name == gallery.target
      id
    end

    # Two columns, or one where they would get too narrow.
    private def pair(ui, &)
      ui.grid(columns: 2, min_column_width: 260, gap: 16) { yield }
    end
  end
end
