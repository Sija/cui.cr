class Gallery < CUI::View
  # A made-up project whose files you drag between folders.
  class ProjectTree < CUI::View
    record Entry, name : String, folder : Int32, size : String, kind : String

    # Each entry names the folder it is in by its index, or -1 at the top level.
    ENTRIES = [
      Entry.new("src", -1, "", "Folder"),
      Entry.new("core.c", 0, "24 KB", "C source"),
      Entry.new("layout.c", 0, "31 KB", "C source"),
      Entry.new("widgets.c", 0, "54 KB", "C source"),
      Entry.new("render", 0, "", "Folder"),
      Entry.new("software.c", 4, "34 KB", "C source"),
      Entry.new("opengl.c", 4, "21 KB", "C source"),
      Entry.new("docs", -1, "", "Folder"),
      Entry.new("guide.md", 7, "18 KB", "Markdown"),
      Entry.new("components.md", 7, "77 KB", "Markdown"),
      Entry.new("assets", -1, "", "Folder"),
      Entry.new("logo.png", 10, "12 KB", "PNG image"),
      Entry.new("README.md", -1, "6 KB", "Markdown"),
      Entry.new("LICENSE", -1, "1 KB", "Text"),
    ]
    OPEN = %w[src docs]

    COLUMNS = [
      CUI::GridColumn.new("Name", 240),
      CUI::GridColumn.new("Size", 90, align: :right, priority: 1),
      CUI::GridColumn.new("Kind", 120, priority: 2),
    ]

    @tree = CUI::Tree.new
    @cursor : Int32?
    @status = "Drag files and folders to move them. Hold over a closed folder to open it."

    def initialize
      reset
    end

    def render(ui : CUI::Frame)
      events = ui.tree_table("project", COLUMNS, @tree, height: 400, cursor: @cursor, guides: true, draggable: true) do |node|
        ui.tree_name(@tree.name(node), icon: icon(node))
        ui.grid_cell(ENTRIES[node].size)
        ui.grid_cell(ENTRIES[node].kind)
      end
      @cursor = events.cursor
      # Every child is there already: a folder that asks for more, such as one
      # emptied by a move, has none.
      events.load.each { |folder| @tree.loaded(folder) }
      events.drop.try { |drop| move(drop) }

      ui.tree_menu("project") { |node| menu(ui, node) }
      ui.row(gap: 8, align: :center, wrap: true) do
        ui.button("Reset", icon: :rotate_ccw, variant: :outline) do
          reset
          @status = "Back to the start."
        end
        ui.muted(@status)
      end
    end

    # The nodes of the tree have the indices of their entries.
    private def reset
      @tree.clear
      ENTRIES.each do |entry|
        @tree.add(entry.name, (entry.folder if entry.folder >= 0), folder: entry.kind == "Folder", open: entry.name.in?(OPEN))
      end
      @cursor = nil
    end

    private def icon(node) : CUI::Icon
      return CUI::Icon::File unless @tree.folder?(node)
      @tree.open?(node) ? CUI::Icon::FolderOpen : CUI::Icon::Folder
    end

    private def move(drop)
      @tree.move(drop)
      folder = drop.place.inside? ? drop.target : @tree.parent(drop.target)
      what = drop.nodes.size == 1 ? @tree.name(drop.nodes.first) : "#{drop.nodes.size} items"
      if folder
        @tree.open(folder) # Keeps the moved entries in view.
        @status = "Moved #{what} into #{@tree.name(folder)}."
      else
        @status = "Moved #{what} to the top level."
      end
    end

    # What a file manager offers on a right click.
    private def menu(ui, node)
      name = @tree.name(node)
      if @tree.folder?(node)
        open = @tree.open?(node)
        ui.menu_item(open ? "Collapse" : "Expand", icon: open ? CUI::Icon::Folder : CUI::Icon::FolderOpen) do
          @tree.open(node, !open)
        end
      else
        ui.menu_item("Open", icon: :external_link) { @status = "Opened #{name}." }
      end
      ui.menu_item("Copy name", icon: :copy) do
        ui.clipboard = name
        @status = "Copied “#{name}”."
      end
      ui.menu_item("Info", icon: :info) { @status = info(node) }
      ui.menu_separator
      ui.menu_item("Move to top level", icon: :arrow_up, disabled: @tree.parent(node).nil?) do
        @tree.move([node], @tree.children.last, :after)
        @status = "Moved #{name} to the top level."
      end
    end

    private def info(node) : String
      entry = ENTRIES[node]
      return "#{entry.name}: #{entry.kind}, #{entry.size}." unless @tree.folder?(node)
      items = @tree.children(node).size
      "#{entry.name}: folder, #{items} item#{"s" unless items == 1}."
    end
  end
end
