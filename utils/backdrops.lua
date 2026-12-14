local wezterm = require('wezterm')
local colors = require('colors.custom')

-- Seeding random numbers before generating for use
-- Known issue with lua math library
-- see: https://stackoverflow.com/questions/20154991/generating-uniform-random-numbers-in-lua
math.randomseed(os.time())
math.random()
math.random()
math.random()

local GLOB_PATTERN = '*.{jpg,jpeg,png,gif,bmp,ico,tiff,pnm,dds,tga}'

---@class BackDrops
---@field current_idx number index of current image
---@field images string[] background images
---@field images_dirs string[] directories of background images
---@field focus_color string background color when in focus mode. Default is `colors.custom.background`
---@field focus_on boolean focus mode on or off
local BackDrops = {}
BackDrops.__index = BackDrops

---@param path string
---@return string
local function with_trailing_slash(path)
   if path:match('/$') then
      return path
   end
   return path .. '/'
end

--- Initialise backdrop controller
---@private
function BackDrops:init()
   local inital = {
      current_idx = 1,
      images = {},
      images_dirs = { wezterm.config_dir .. '/backdrops/' },
      focus_color = colors.background,
      focus_on = false,
   }
   local backdrops = setmetatable(inital, self)
   return backdrops
end

---Replace image directories with a single path (drops the default backdrops dir).
---Prefer `add_images_dir` if you want to keep the bundled wallpapers too.
---
--- INFO:
---  This function must be invoked before `set_images()`
---
---@param path string directory of background images
function BackDrops:set_images_dir(path)
   self.images_dirs = { with_trailing_slash(path) }
   return self
end

---Add another wallpaper directory (keeps existing dirs, including the default).
---Must be invoked before `set_images()`.
---@param path string directory of background images
function BackDrops:add_images_dir(path)
   table.insert(self.images_dirs, with_trailing_slash(path))
   return self
end

---MUST BE RUN BEFORE ALL OTHER `BackDrops` functions
---Sets the `images` after instantiating `BackDrops`.
---
--- INFO:
---   During the initial load of the config, this function can only invoked in `wezterm.lua`.
---   WezTerm's fs utility `glob` (used in this function) works by running on a spawned child process.
---   This throws a coroutine error if the function is invoked in outside of `wezterm.lua` in the -
---   initial load of the Terminal config.
function BackDrops:set_images()
   local images = {}
   local seen = {}
   for _, dir in ipairs(self.images_dirs) do
      for _, file in ipairs(wezterm.glob(dir .. GLOB_PATTERN)) do
         if not seen[file] then
            seen[file] = true
            table.insert(images, file)
         end
      end
   end
   self.images = images
   return self
end

---Override the default `focus_color`
---Default `focus_color` is `colors.custom.background`
---@param focus_color string background color when in focus mode
function BackDrops:set_focus(focus_color)
   self.focus_color = focus_color
   return self
end

---Whether a backdrop path is an animated GIF
---@private
---@param path string?
---@return boolean
function BackDrops:_is_gif(path)
   return path ~= nil and path:lower():match('%.gif$') ~= nil
end

---Indices of non-GIF images (preferred for random/startup to avoid BlobLease crashes)
---@private
---@return number[]
function BackDrops:_static_indices()
   local idxs = {}
   for idx, file in ipairs(self.images) do
      if not self:_is_gif(file) then
         table.insert(idxs, idx)
      end
   end
   return idxs
end

---Create the `background` options with the current image
---@private
---@return table
function BackDrops:_create_opts()
   local image = self.images[self.current_idx]

   -- Animated GIFs are dimmed much less than photos so the motion stays
   -- visible, while still keeping enough overlay for readable text.
   local is_animated = self:_is_gif(image)
   local overlay_opacity = is_animated and 0.78 or 0.96

   -- Slow GIF playback: fewer decoded frames in the BlobLease cache, which
   -- on older WezTerm builds live under TMPDIR and get wiped after sleep.
   local file_source = is_animated and { path = image, speed = 0.35 } or image

   return {
      {
         source = { File = file_source },
         horizontal_align = 'Center',
      },
      {
         source = { Color = colors.background },
         height = '120%',
         width = '120%',
         vertical_offset = '-10%',
         horizontal_offset = '-10%',
         opacity = overlay_opacity,
      },
   }
end

---Create the `background` options for focus mode
---@private
---@return table
function BackDrops:_create_focus_opts()
   return {
      {
         source = { Color = self.focus_color },
         height = '120%',
         width = '120%',
         vertical_offset = '-10%',
         horizontal_offset = '-10%',
         opacity = 1,
      },
   }
end

---Set the initial options for `background`
---@param focus_on boolean? focus mode on or off
function BackDrops:initial_options(focus_on)
   focus_on = focus_on or false
   assert(type(focus_on) == 'boolean', 'BackDrops:initial_options - Expected a boolean')

   self.focus_on = focus_on
   if focus_on then
      return self:_create_focus_opts()
   end

   return self:_create_opts()
end

---Override the current window options for background
---@private
---@param window any WezTerm Window see: https://wezfurlong.org/wezterm/config/lua/window/index.html
---@param background_opts table background option
function BackDrops:_set_opt(window, background_opts)
   window:set_config_overrides({
      background = background_opts,
      enable_tab_bar = window:effective_config().enable_tab_bar,
   })
end

---Override the current window options for background with focus color
---@private
---@param window any WezTerm Window see: https://wezfurlong.org/wezterm/config/lua/window/index.html
function BackDrops:_set_focus_opt(window)
   local opts = {
      background = {
         {
            source = { Color = self.focus_color },
            height = '120%',
            width = '120%',
            vertical_offset = '-10%',
            horizontal_offset = '-10%',
            opacity = 1,
         },
      },
      enable_tab_bar = window:effective_config().enable_tab_bar,
   }
   window:set_config_overrides(opts)
end

---Convert the `files` array to a table of `InputSelector` choices
---see: https://wezfurlong.org/wezterm/config/lua/keyassignment/InputSelector.html
function BackDrops:choices()
   local choices = {}
   for idx, file in ipairs(self.images) do
      table.insert(choices, {
         id = tostring(idx),
         label = file:match('([^/]+)$'),
      })
   end
   return choices
end

---Select a random background from the loaded `files`
---Pass in `Window` object to override the current window options
---Prefers static images so startup/random doesn't land on GIFs (BlobLease crash).
---@param window any? WezTerm `Window` see: https://wezfurlong.org/wezterm/config/lua/window/index.html
function BackDrops:random(window)
   local static = self:_static_indices()
   if #static > 0 then
      self.current_idx = static[math.random(#static)]
   elseif #self.images > 0 then
      self.current_idx = math.random(#self.images)
   else
      self.current_idx = 1
   end

   if window ~= nil then
      self:_set_opt(window, self:_create_opts())
   end
end

---Cycle the loaded `files` and select the next background
---@param window any WezTerm `Window` see: https://wezfurlong.org/wezterm/config/lua/window/index.html
function BackDrops:cycle_forward(window)
   self:_step(1)
   self:_set_opt(window, self:_create_opts())
end

---Move `current_idx` by `dir` (1 or -1), wrapping around and skipping animated
---GIFs, which redraw the window non-stop (pick them with the chooser or Matrix key)
---@private
---@param dir number 1 for next, -1 for previous
function BackDrops:_step(dir)
   local n = #self.images
   if n == 0 then return end
   for _ = 1, n do
      self.current_idx = (self.current_idx - 1 + dir) % n + 1
      if not self:_is_gif(self.images[self.current_idx]) then return end
   end
end

---Cycle the loaded `files` and select the previous background
---@param window any WezTerm `Window` see: https://wezfurlong.org/wezterm/config/lua/window/index.html
function BackDrops:cycle_back(window)
   self:_step(-1)
   self:_set_opt(window, self:_create_opts())
end

---Set a specific background from the `files` array
---@param window any WezTerm `Window` see: https://wezfurlong.org/wezterm/config/lua/window/index.html
---@param idx number index of the `files` array
function BackDrops:set_img(window, idx)
   if idx > #self.images or idx < 0 then
      wezterm.log_error('Index out of range')
      return
   end

   self.current_idx = idx
   self:_set_opt(window, self:_create_opts())
end

---Find the index of a loaded image by its file name (e.g. `matrix-rain.gif`)
---@private
---@param name string file name to search for
---@return number? index index in the `images` array, or nil if not found
function BackDrops:_find_image(name)
   for idx, file in ipairs(self.images) do
      if file:match('([^/]+)$') == name then
         return idx
      end
   end
   return nil
end

---Toggle the animated Matrix-rain wallpaper on/off.
---When turning off, the previously active background is restored.
---@param window any WezTerm `Window` see: https://wezfurlong.org/wezterm/config/lua/window/index.html
function BackDrops:toggle_matrix(window)
   local matrix_idx = self:_find_image('matrix-rain.gif')
   if not matrix_idx then
      wezterm.log_error(
         'BackDrops:toggle_matrix - matrix-rain.gif not found in ' .. table.concat(self.images_dirs, ', ')
      )
      return
   end

   if self.current_idx == matrix_idx then
      local restore = self.prev_idx or 1
      if restore == matrix_idx then
         restore = 1
      end
      self.current_idx = restore
   else
      self.prev_idx = self.current_idx
      self.current_idx = matrix_idx
   end

   self:_set_opt(window, self:_create_opts())
end

---Toggle the focus mode
---@param window any WezTerm `Window` see: https://wezfurlong.org/wezterm/config/lua/window/index.html
function BackDrops:toggle_focus(window)
   local background_opts

   if self.focus_on then
      background_opts = self:_create_opts()
      self.focus_on = false
   else
      background_opts = self:_create_focus_opts()
      self.focus_on = true
   end

   self:_set_opt(window, background_opts)
end

return BackDrops:init()
