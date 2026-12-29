class Gallery < CUI::View
  # A small shell over the *folder*.
  class Shell < CUI::View
    HELP = {
      "ls"     => "the folder above",
      "colors" => "the 16 colors",
      "build"  => "a progress bar",
      "echo"   => "prints its words",
      "clear"  => "empties the screen",
    }

    property folder = "."

    @screen = CUI::TerminalBuffer.new(lines: 1024, bytes: 64 * 1024)

    def initialize
      @screen << "Type \e[1mhelp\e[0m for the commands.\n"
    end

    def render(ui : CUI::Frame)
      result = ui.terminal("shell", @screen, height: 300, prompt: "> ")
      result.command.try { |command| run(command) }
      ui.toast("Interrupted") if result.interrupt
    end

    private def run(command)
      name, _, rest = command.partition(' ')
      case name
      when "echo" then @screen << "#{rest}\n"
      else
        case command
        when "help"   then HELP.each { |entry, about| @screen << "  \e[36m#{entry}\e[0m#{" " * (8 - entry.size)}#{about}\n" }
        when "ls"     then list
        when "colors" then colors
        when "build"  then build
        when "clear"  then @screen.clear
        when ""       then nil
        else               @screen << "\e[31m#{command}: command not found\e[0m\n"
        end
      end
    end

    private def list
      Dir.each_child(folder) do |name|
        next if name.starts_with?('.')
        @screen << (Dir.exists?(Path[folder, name]) ? "\e[1;34m#{name}/\e[0m\n" : "#{name}\n")
      end
    rescue File::Error
      @screen << "\e[31mls: cannot read this folder\e[0m\n"
    end

    private def colors
      {30..37, 90..97}.each do |codes|
        @screen << codes.join(' ') { |code| "\e[#{code}m██\e[0m" } << "\n"
      end
    end

    private def build
      (0..20).each { |step| @screen << "\r\e[32m#{"█" * step}#{"░" * (20 - step)}\e[0m #{(step * 5).to_s.rjust(3)}%" }
      @screen << "\n\e[32mdone\e[0m\n"
    end
  end
end
