# Compares the sizes, field offsets and constants of C with those in `LibCUI`, and
# links every declared function. Needs a built CUI, and works on Unix only:
#
# ```text
# crystal run tools/check_abi.cr
# ```
require "../src/cui/lib_cui"

ROOT = Path[__DIR__].parent

LINK_FLAGS = {% if flag?(:darwin) %}
               %w[-framework Cocoa -framework QuartzCore -framework OpenGL]
             {% else %}
               %w[-lX11 -ldl -lm -lpthread]
             {% end %}

# A size, an offset or a constant, by its expression in C.
record Entry,
  expression : String,
  value : Int32

def entries_of(type : T.class) : Array(Entry) forall T
  {% begin %}
    {% name = "cui_#{T.name.split("::").last.underscore.id}" %}
    [
      Entry.new("sizeof({{ name.id }})", sizeof(T)),
      {% unless T <= Enum %}
        {% for ivar in T.instance_vars %}
          # The generator appends an underscore to the names that Crystal reserves.
          {% field = ivar.name.gsub(/_$/, "") %}

          Entry.new("offsetof({{ name.id }}, {{ field }})", offsetof(T, @{{ ivar.name }})),
          # Padding can keep the offsets the same when the size of a field is wrong.
          # A callback is a plain pointer inside a C type, unlike a `Proc` elsewhere.
          Entry.new("sizeof((({{ name.id }} *)0)->{{ field }})", sizeof({{ ivar.type <= Proc ? "Void*".id : ivar.type }})),
        {% end %}
      {% end %}
    ]
  {% end %}
end

def collect_entries : Array(Entry)
  entries = [] of Entry
  {% for name in LibCUI.constants %}
    {% constant = LibCUI.constant(name) %}
    {% if constant.is_a?(NumberLiteral) %}
      entries << Entry.new("CUI_{{ name }}", LibCUI::{{ name }})
    {% elsif constant.is_a?(TypeNode) && (constant.struct? || constant <= Enum) %}
      entries.concat entries_of(LibCUI::{{ name }})
    {% end %}
  {% end %}
  entries
end

def c_source(functions : Array(String), entries : Array(Entry)) : String
  String.build do |io|
    io.puts "#include <cui/cui_app.h>"
    io.puts "#include <cui/cui_render.h>"
    io.puts "#include <stddef.h>"
    io.puts "#include <stdio.h>"

    # The array keeps the linker from leaving any of them out.
    io << "void *volatile functions[] = {"
    functions.join(io, ", ") do |function|
      io << "(void *)&" << function
    end
    io.puts "};"

    io.puts "int main(void) {"
    entries.each do |entry|
      io.puts %[printf("%d\\n", (int)#{entry.expression});]
    end
    io.puts "}"
  end
end

# The values that the C compiler has for *entries*.
def native_values(functions : Array(String), entries : Array(Entry)) : Array(Int32)
  executable = File.tempname("cui-abi")
  source = IO::Memory.new(c_source(functions, entries))
  arguments = [
    "-I#{ROOT.join("lib", "cui-native", "include")}", "-x", "c", "-", "-x", "none",
    ROOT.join("lib", "native-build", "libcui.a").to_s, *LINK_FLAGS, "-o", executable,
  ]
  status = Process.run(ENV.fetch("CC", "cc"), arguments, input: source, output: :inherit, error: :inherit)
  abort "The declarations do not compile or link" unless status.success?

  output = IO::Memory.new
  status = Process.run(executable, output: output, error: :inherit)
  abort "The program that reads the C types failed" unless status.success?

  output.to_s.lines.map(&.to_i)
ensure
  File.delete?(executable) if executable
end

functions = {{ LibCUI.class.methods.map { |method| "cui_#{method.name}" } }}
entries = collect_entries
mismatches = entries.zip(native_values(functions, entries))
  .reject { |entry, value| entry.value == value }

if mismatches.present?
  mismatches.each do |entry, value|
    STDERR.puts "#{entry.expression}: #{entry.value} in Crystal, #{value} in C"
  end
  abort "#{mismatches.size} of #{entries.size} sizes, offsets and constants differ"
end

puts "#{functions.size} symbols linked, #{entries.size} sizes, offsets and constants matched"
