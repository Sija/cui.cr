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
      native(GridColumn.new(title: "Name", width: 240)),
      native(GridColumn.new(title: "Size", width: 90, align: :right, priority: 1)),
      native(GridColumn.new(title: "Kind", width: 120, priority: 2)),
    ]

    @nodes = [] of LibCUI::TreeNode
    @root = 0
    @cursor = -1
    @status = "Drag files and folders to move them. Hold over a closed folder to open it."

    def initialize
      reset
    end

    def render(ui : CUI::Frame)
      native ui.tree_table_begin("project", COLUMNS, COLUMNS.size, @nodes, @nodes.size, height: 400, root: @root,
        cursor: pointerof(@cursor), guides: true, draggable: true,
        label: ->(_user : Void*, node : Int32) { ENTRIES[node].name.to_unsafe })
      while (node = native ui.tree_table_row) >= 0
        native ui.tree_table_name(ENTRIES[node].name, icon(node))
        native ui.data_grid_cell_text(ENTRIES[node].size)
        native ui.data_grid_cell_text(ENTRIES[node].kind)
      end
      events = native ui.tree_table_end
      # Every child is linked already: a folder that asks for more, such as one
      # emptied by a move, has none.
      events.load.to_slice(events.load_count).each { |folder| clear(folder, LibCUI::TREE_LOADING) }
      drop(events) if events.drop_count > 0

      chosen = -1
      native ui.tree_table_menu("project", pointerof(chosen)) { menu(ui, chosen) }
      ui.row(gap: 8, align: :center, wrap: true) do
        ui.button("Reset", icon: :rotate_ccw, variant: :outline) do
          reset
          @status = "Back to the start."
        end
        ui.muted(@status)
      end
    end

    private def reset
      last = {} of Int32 => Int32 # The last child linked so far, per folder.
      @nodes = Array.new(ENTRIES.size) do |index|
        LibCUI::TreeNode.new(parent: ENTRIES[index].folder, first_child: -1, next_sibling: -1, flags: 0)
      end
      ENTRIES.each_with_index do |entry, index|
        set(index, LibCUI::TREE_HAS_CHILDREN) if entry.kind == "Folder"
        set(index, LibCUI::TREE_OPEN) if entry.name.in?(OPEN)
        if previous = last[entry.folder]?
          node(previous).value.next_sibling = index
        elsif entry.folder >= 0
          node(entry.folder).value.first_child = index
        end
        last[entry.folder] = index
      end
      @root = 0
      @cursor = -1
    end

    private def node(index) : LibCUI::TreeNode*
      @nodes.to_unsafe + index
    end

    private def set(index, flag)
      node(index).value.flags = @nodes[index].flags | flag
    end

    private def clear(index, flag)
      node(index).value.flags = @nodes[index].flags & ~flag.to_u32
    end

    private def folder?(index) : Bool
      @nodes[index].flags.bits_set?(LibCUI::TREE_HAS_CHILDREN)
    end

    private def open?(index) : Bool
      @nodes[index].flags.bits_set?(LibCUI::TREE_OPEN)
    end

    private def icon(index) : CUI::Icon
      return CUI::Icon::File unless folder?(index)
      open?(index) ? CUI::Icon::FolderOpen : CUI::Icon::Folder
    end

    private def siblings_from(index) : Array(Int32)
      siblings = [] of Int32
      while index >= 0
        siblings << index
        index = @nodes[index].next_sibling
      end
      siblings
    end

    private def drop(events)
      target = events.drop_target
      move(events.dropped, events.drop_count, target, events.drop_where)
      folder = events.drop_where == LibCUI::TREE_DROP_INSIDE ? target : @nodes[target].parent
      what = events.drop_count == 1 ? ENTRIES[events.dropped.value].name : "#{events.drop_count} items"
      if folder >= 0
        set(folder, LibCUI::TREE_OPEN) # Keeps the moved entries in view.
        @status = "Moved #{what} into #{ENTRIES[folder].name}."
      else
        @status = "Moved #{what} to the top level."
      end
    end

    private def move(moved : Int32*, count, target, place)
      @root = LibCUI.tree_move(@nodes, @nodes.size, @root, moved, count, target, place)
    end

    # What a file manager offers on a right click.
    private def menu(ui, index)
      entry = ENTRIES[index]
      if folder?(index)
        open = open?(index)
        ui.menu_item(open ? "Collapse" : "Expand", icon: open ? CUI::Icon::Folder : CUI::Icon::FolderOpen) do
          open ? clear(index, LibCUI::TREE_OPEN) : set(index, LibCUI::TREE_OPEN)
        end
      else
        ui.menu_item("Open", icon: :external_link) { @status = "Opened #{entry.name}." }
      end
      ui.menu_item("Copy name", icon: :copy) do
        ui.clipboard = entry.name
        @status = "Copied “#{entry.name}”."
      end
      ui.menu_item("Info", icon: :info) { @status = info(index) }
      ui.menu_separator
      ui.menu_item("Move to top level", icon: :arrow_up, disabled: @nodes[index].parent < 0) do
        move(pointerof(index), 1, siblings_from(@root).last, LibCUI::TREE_DROP_AFTER)
        @status = "Moved #{entry.name} to the top level."
      end
    end

    private def info(index) : String
      entry = ENTRIES[index]
      return "#{entry.name}: #{entry.kind}, #{entry.size}." unless folder?(index)
      items = siblings_from(@nodes[index].first_child).size
      "#{entry.name}: folder, #{items} item#{"s" unless items == 1}."
    end
  end
end
