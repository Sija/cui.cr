# Immediate-mode views and native bindings for CUI.
module CUI
  VERSION = "0.1.0-dev"
end

{% if flag?(:darwin) %}
  @[Link(ldflags: "\"#{__DIR__}/../lib/native-build/libcui.a\" -framework Cocoa -framework QuartzCore -framework OpenGL")]
{% elsif flag?(:win32) %}
  @[Link(ldflags: "\"#{__DIR__}/../lib/native-build/Release/cui.lib\" user32.lib gdi32.lib opengl32.lib shell32.lib imm32.lib dwmapi.lib comdlg32.lib ole32.lib")]
{% else %}
  @[Link(ldflags: "\"#{__DIR__}/../lib/native-build/libcui.a\" -lX11 -ldl -lm -lpthread")]
{% end %}
lib LibCUI
end

require "./cui/lib_cui"
require "./cui/icon"
require "./cui/context"
require "./cui/view"
require "./cui/interaction"
require "./cui/controls"
require "./cui/app"
