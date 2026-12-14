return {
   -- behaviours
   automatically_reload_config = true,
   -- use macOS full screen (own Space): sizes correctly on external monitors
   native_macos_fullscreen_mode = true,
   -- Enable the Unicode Bidirectional Algorithm so mixed Persian+English
   -- text (in tabs, pane titles, terminal output) renders in the correct
   -- visual order instead of being mirrored or scrambled.
   bidi_enabled = true,
   bidi_direction = 'AutoLeftToRight',
   exit_behavior = 'CloseOnCleanExit', -- if the shell program exited with a successful status
   exit_behavior_messaging = 'Verbose',
   -- status_update_interval: set in the "BOTTOM BAR" block in wezterm.lua
   audible_bell = 'Disabled',

   scrollback_lines = 20000,

   hyperlink_rules = {
      -- Matches: a URL in parens: (URL)
      {
         regex = '\\((\\w+://\\S+)\\)',
         format = '$1',
         highlight = 1,
      },
      -- Matches: a URL in brackets: [URL]
      {
         regex = '\\[(\\w+://\\S+)\\]',
         format = '$1',
         highlight = 1,
      },
      -- Matches: a URL in curly braces: {URL}
      {
         regex = '\\{(\\w+://\\S+)\\}',
         format = '$1',
         highlight = 1,
      },
      -- Matches: a URL in angle brackets: <URL>
      {
         regex = '<(\\w+://\\S+)>',
         format = '$1',
         highlight = 1,
      },
      -- Then handle URLs not wrapped in brackets
      {
         regex = '\\b\\w+://\\S+[)/a-zA-Z0-9-]+',
         format = '$0',
      },
      -- implicit mailto link
      {
         regex = '\\b\\w+@[\\w-]+(\\.[\\w-]+)+\\b',
         format = 'mailto:$0',
      },
      -- "src/main.rs:42" / "/abs/path/file.go:7:3" -> open in nvim
      -- (editfile: links are handled by 'open-uri' in events/workflow.lua)
      {
         regex = [[(?:^|[\s"'`(\[{<])((?:~|\.{1,2})?/?(?:[\w.@+-]+/)*[\w.@+-]+\.[A-Za-z][A-Za-z0-9]*:\d+(?::\d+)?)]],
         format = 'editfile:$1',
         highlight = 1,
      },
   },
}
