module CUI
  # What happened in `Frame#path_bar`: the index of a *clicked* segment, and a path
  # that was typed and *submitted*.
  record PathBarResult, clicked : Int32?, submitted : String?, editing : Bool

  # What happened in `Frame#file_browser`: a file *picked* with a double click or
  # Enter, and the *selected* entry.
  record FileBrowserResult, picked : Path?, selected : Path?, navigated : Bool, error : Bool
end

class CUI::Frame
  # The path to the current place, whose segments are clickable. A click on its
  # empty part edits it as text, unless *editable* is off.
  #
  # With *menus*, the chevrons open a `#path_bar_menu`.
  def path_bar(id : String, segments : Array(String), *, icon : Icon | String? = nil,
               text : String? = nil, placeholder : String? = nil, size : ControlSize = :md,
               menus : Bool = false, editable : Bool = true,
               width : Size | Number? = nil) : PathBarResult
    opts = LibCUI::PathBarOpts.new(size: size, width: extent(width), menus: menus, no_edit: !editable)
    opts.icon = glyph(icon)
    opts.text = cstr(text)
    opts.placeholder = cstr(placeholder)
    result = LibCUI.path_bar_ex(self, id, kept_labels(segments), segments.size, pointerof(opts))
    PathBarResult.new(found(result.clicked),
      (String.new(result.submitted) if result.submitted), result.editing)
  end

  # The menu of a chevron in the `#path_bar` called *id*. Call it after the bar.
  # Yields the index of the segment whose children to list.
  def path_bar_menu(id : String, & : Int32 ->) : Nil
    segment = -1
    return unless LibCUI.path_bar_menu_begin(self, id, pointerof(segment))
    overlays.add_menu
    begin
      yield segment
    ensure
      LibCUI.path_bar_menu_end(self)
    end
  end

  # Browses the local disk. *folder* holds the path of the folder shown, and
  # changes as the user moves around.
  #
  # *extensions* limits the files. *places* are the folders of the sidebar, by
  # default the user's own and the drives. An empty list hides it.
  #
  # ```
  # folder = CUI::TextBuffer.new(Path.home.to_s, capacity: 4096)
  # ui.file_browser("files", folder).picked.try { |path| open(path) }
  # ```
  def file_browser(id : String, folder : TextBuffer, *, extensions : Array(String) = [] of String,
                   folders_only : Bool = false, hidden : Bool = false,
                   places : Array(Path | String)? = nil, width : Size | Number? = nil,
                   height : Size | Number? = nil) : FileBrowserResult
    opts = LibCUI::FileBrowserOpts.new(width: extent(width), height: extent(height),
      folders_only: folders_only, hidden: hidden)
    opts.filter = file_filter(extensions)
    if places
      opts.no_places = places.empty?
      opts.places = kept_labels(places.map(&.to_s))
      opts.place_count = places.size
    end
    result = LibCUI.file_browser_ex(self, id, folder, LibC::SizeT.new(folder.capacity + 1), pointerof(opts))
    FileBrowserResult.new((Path[String.new(result.picked)] if result.picked),
      (Path[String.new(result.selected)] if result.selected), result.navigated, result.error)
  end

  # A dialog for opening a file, drawn by CUI. Returns the chosen path once and
  # closes *state*. `Window#open_file` asks with the system's own dialog.
  #
  # *save* asks where to save instead, and *folders* for a folder. *start* is the
  # folder to begin in.
  def file_picker(id : String, state : Disclosure, *, save : Bool = false, folders : Bool = false,
                  title : String? = nil, start : Path | String? = nil, name : String? = nil,
                  extensions : Array(String) = [] of String, filter_name : String? = nil) : Path?
    opts = LibCUI::FilePickerOpts.new(save: save, folders: folders)
    opts.title = cstr(title)
    opts.start = cstr(start.try(&.to_s))
    opts.name = cstr(name)
    opts.filter = file_filter(extensions)
    opts.filter_label = cstr(filter_name)
    overlays.add_dialog(state)
    buffer = Bytes.new(4096)
    return unless LibCUI.file_picker_ex(self, id, state, buffer, LibC::SizeT.new(buffer.size), pointerof(opts))
    Path[String.new(buffer.to_unsafe)]
  end

  private def file_filter(extensions : Array(String)) : UInt8*
    return Pointer(UInt8).null if extensions.empty?
    cstr(extensions.map { |extension| "*.#{extension.lchop('.')}" }.join(';'))
  end
end
