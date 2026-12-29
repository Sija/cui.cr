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

    @text = Bytes.new(64 * 1024)
    @lines = Slice(LibCUI::TerminalLine).new(1024, LibCUI::TerminalLine.new)
    @screen = LibCUI::TerminalBuffer.new

    def initialize
      LibCUI.terminal_init(pointerof(@screen), @text, @text.size, @lines, @lines.size)
      print "Type \e[1mhelp\e[0m for the commands.\n"
    end

    def render(ui : CUI::Frame)
      result = native ui.terminal("shell", pointerof(@screen), height: 300, prompt: "> ")
      run(String.new(result.command)) if result.command
      ui.toast("Interrupted") if result.interrupt
    end

    private def print(output : String)
      LibCUI.terminal_write(pointerof(@screen), output, output.bytesize)
    end

    private def run(command)
      name, _, rest = command.partition(' ')
      case name
      when "echo" then print "#{rest}\n"
      else
        case command
        when "help"   then HELP.each { |entry, about| print "  \e[36m#{entry}\e[0m#{" " * (8 - entry.size)}#{about}\n" }
        when "ls"     then list
        when "colors" then colors
        when "build"  then build
        when "clear"  then LibCUI.terminal_clear(pointerof(@screen))
        when ""       then nil
        else               print "\e[31m#{command}: command not found\e[0m\n"
        end
      end
    end

    private def list
      Dir.each_child(folder) do |name|
        next if name.starts_with?('.')
        print Dir.exists?(Path[folder, name]) ? "\e[1;34m#{name}/\e[0m\n" : "#{name}\n"
      end
    rescue File::Error
      print "\e[31mls: cannot read this folder\e[0m\n"
    end

    private def colors
      {30..37, 90..97}.each do |codes|
        print codes.join(' ') { |code| "\e[#{code}m██\e[0m" } + "\n"
      end
    end

    private def build
      (0..20).each { |step| print "\r\e[32m#{"█" * step}#{"░" * (20 - step)}\e[0m #{(step * 5).to_s.rjust(3)}%" }
      print "\n\e[32mdone\e[0m\n"
    end
  end
end
