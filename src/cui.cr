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
require "./cui/types"
require "./cui/icon"
require "./cui/color"
require "./cui/frame_state"
require "./cui/context"
require "./cui/options"
require "./cui/open_overlays"
require "./cui/view"
require "./cui/layout"
require "./cui/text"
require "./cui/buttons"
require "./cui/controls"
require "./cui/inputs"
require "./cui/navigation"
require "./cui/images"
require "./cui/overlays"
require "./cui/feedback"
require "./cui/data"
require "./cui/charts"
require "./cui/canvas"
require "./cui/shell"
require "./cui/code"
require "./cui/social"
require "./cui/actions"
require "./cui/pickers"
require "./cui/disclosures"
require "./cui/data_grid"
require "./cui/tree_table"
require "./cui/files"
require "./cui/visualizations"
require "./cui/effects"
require "./cui/assistant"
require "./cui/voice"
require "./cui/planning"
require "./cui/nodes"
require "./cui/developer"
require "./cui/creative"
require "./cui/timeline"
require "./cui/project"
require "./cui/testing"
require "./cui/monitoring"
require "./cui/instruments"
require "./cui/collaboration"
require "./cui/semantics"
require "./cui/interaction"
require "./cui/theme"
require "./cui/app"
