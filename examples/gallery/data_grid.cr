require "./page"

class Gallery::DataGrid < Gallery::Page
  title "Data grid", :grid3x3

  PEOPLE  = 2_000
  FIRST   = %w[Maya Priya Jonas Lena Sam Tomas Aiko Daniel Rosa Omar Elif Ben Nora Kwame Hana Felix]
  LAST    = %w[Okafor Nair Berg Fischer Whitfield Rivera Tanaka Mensah Delgado Haddad Kaya Carter Lindqvist Asante Novak Moreau]
  TEAMS   = %w[Engine Design Platform Docs Growth]
  FILTERS = [
    native(FilterField.new(name: "Team", icon: :users, options: TEAMS, option_count: TEAMS.size)),
    native(FilterField.new(name: "Status", icon: :circle_dot, options: %w[Active Away Invited], option_count: 3)),
    native(FilterField.new(name: "Role", icon: :key_round, options: %w[Owner Admin Member], option_count: 3)),
  ]

  COLUMNS = [
    native(GridColumn.new(title: "Name", width: 200, sortable: true)),
    native(GridColumn.new(title: "Email", width: 196)),
    native(GridColumn.new(title: "Team", width: 110, sortable: true)),
    native(GridColumn.new(title: "Commits", width: 96, align: :right, sortable: true)),
    native(GridColumn.new(title: "Score", width: 130, align: :right, sortable: true)),
  ]

  TREE_COLUMNS = [
    CUI::Column.new("Name"),
    CUI::Column.new("Files", width: 80, align: :right),
    CUI::Column.new("Size", width: 100, align: :right),
  ]

  class Person
    getter index : Int32
    getter name : CUI::TextBuffer
    getter email : String
    getter team : String
    getter commits : Int32
    getter score : Float32

    def initialize(@index : Int32)
      # A cheap hash, so neighbouring rows do not repeat each other.
      hash = index.to_u32 &* 2654435761_u32
      hash = (hash ^ (hash >> 15)) &* 2246822519_u32
      hash ^= hash >> 13
      first, last = FIRST[hash % 16], LAST[(hash >> 4) % 16]
      @name = CUI::TextBuffer.new("#{first} #{last}", capacity: 47)
      @email = "#{first}.#{last[0]}#{(hash >> 8) % 90 + 10}@cui.dev".downcase
      @team = TEAMS[(hash >> 12) % 5]
      @commits = ((hash >> 16) % 1400).to_i + 12
      @score = ((hash >> 3) % 1000).to_f32 / 10
    end
  end

  @people : Array(Person) = Array.new(PEOPLE) { |index| Person.new(index) }
  @selected = Array(Bool).new(PEOPLE, false)
  @sort = CUI::TableSort.new(3, descending: true)
  @sorted_by : {Int32?, Bool}?
  @filters = [0b101_u32, 0_u32, 0_u32] # A bit for each option.
  @search = CUI::TextBuffer.new(capacity: 63)
  @source = CUI::Disclosure.new(true)
  @widgets = CUI::Disclosure.new

  def render(ui : CUI::Frame)
    sort_people
    section(ui, "Filter bar", "Chips for active filters, values in a list, and a search.")
    native ui.filter_bar("filters", FILTERS, FILTERS.size, @filters, @search, @search.capacity + 1)
    section(ui, "Data grid", "2,000 rows, virtualized. Sort, resize columns, select with Shift and #{PRIMARY_NAME}, edit names with a double click.")
    grid(ui)
    section(ui, "Tree table", "Tree cells inside a table: disclosure, indentation, totals.",
      components: ["Tree cells in a table"])
    tree_table(ui)
  end

  private def sort_people
    sorting = {@sort.column, @sort.descending?}
    return if sorting == @sorted_by
    @sorted_by = sorting
    @people.sort! do |a, b|
      order = compare(a, b)
      @sort.descending? ? -order : order
    end
  end

  private def compare(a, b) : Int32
    case @sort.column
    when 0 then a.name.value <=> b.name.value
    when 2 then a.team <=> b.team
    when 3 then a.commits <=> b.commits
    when 4 then (a.score <=> b.score) || 0
    else        a.index <=> b.index
    end
  end

  private def grid(ui)
    any_selected = @selected.includes?(true)
    first = last = 0
    if native ui.data_grid_begin("people", COLUMNS, COLUMNS.size, PEOPLE, pointerof(first), pointerof(last), height: 420,
         selected: @selected, sort: @sort)
      (first...last).each { |index| person_row(ui, index) }
      native ui.data_grid_end
    end
    ui.muted(any_selected ? "Rows selected. Press Esc to clear." : "Click a row, Shift+click to select a range, #{PRIMARY_NAME}+A for all.")
  end

  private def person_row(ui, index)
    person = @people[index]
    native ui.data_grid_row(index)
    native ui.data_grid_cell
    ui.avatar(person.name.value, size: 24)
    native ui.data_grid_edit(person.name, person.name.capacity + 1)
    native ui.data_grid_cell_text(person.email)
    native ui.data_grid_cell
    ui.badge(person.team)
    native ui.data_grid_cell_text(person.commits.to_s)
    native ui.data_grid_cell
    ui.progress(person.score / 100, width: 70, height: 5)
    ui.text("%.1f" % person.score, tabular: true, size: 13, color: :text_secondary)
  end

  private def tree_table(ui)
    ui.table("tree", TREE_COLUMNS) do
      tree_row(ui, "src", 0, @source, :folder, "42", "1.2 MB")
      if @source.open?
        tree_row(ui, "ui", 1, @widgets, :folder, "18", "640 KB")
        tree_row(ui, "button.c", 2, nil, :file, "1", "24 KB") if @widgets.open?
        tree_row(ui, "main.c", 1, nil, :file, "1", "8 KB")
      end
      tree_row(ui, "README.md", 0, nil, :file_text, "1", "12 KB")
    end
  end

  private def tree_row(ui, name, depth, children : CUI::Disclosure?, icon : CUI::Icon, files, size)
    ui.table_row do
      ui.table_cell { native ui.tree_cell(name, depth, !children.nil?, children, icon) }
      ui.table_cell(files)
      ui.table_cell(size)
    end
  end
end
