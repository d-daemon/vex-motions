-- A small task list: add, finish, sort and print tasks.
local Tasks = {}
Tasks.__index = Tasks

local PRIORITY = { low = 1, normal = 2, high = 3 }
local DEFAULT = { priority = "normal", done = false, tags = {} }

local function copy(source)
  local result = {}
  for key, value in pairs(source) do
    result[key] = type(value) == "table" and copy(value) or value
  end
  return result
end

local function trim(text)
  return (text:gsub("^%s+", ""):gsub("%s+$", ""))
end

function Tasks.new(options)
  options = options or {}
  local self = setmetatable({}, Tasks)
  self.items = {}
  self.next_id = options.first_id or 1
  self.on_change = options.on_change or function() end
  return self
end

function Tasks:add(title, options)
  title = trim(title or "")
  if title == "" then
    return nil, "a task needs a title"
  end

  local task = copy(DEFAULT)
  for key, value in pairs(options or {}) do
    task[key] = value
  end
  task.id = self.next_id
  task.title = title
  self.next_id = self.next_id + 1
  table.insert(self.items, task)
  self.on_change("add", task)
  return task
end

function Tasks:find(id)
  for index, task in ipairs(self.items) do
    if task.id == id then
      return task, index
    end
  end
end

function Tasks:finish(id)
  local task = self:find(id)
  if not task then
    return false
  end
  task.done = true
  self.on_change("finish", task)
  return true
end

function Tasks:remove(id)
  local task, index = self:find(id)
  if index then
    table.remove(self.items, index)
    self.on_change("remove", task)
  end
  return task
end

-- Unfinished first, then by priority, then in the order added.
function Tasks:sorted()
  local list = {}
  for _, task in ipairs(self.items) do
    list[#list + 1] = task
  end
  table.sort(list, function(left, right)
    if left.done ~= right.done then
      return right.done
    end
    local a, b = PRIORITY[left.priority], PRIORITY[right.priority]
    if a ~= b then
      return a > b
    end
    return left.id < right.id
  end)
  return list
end

function Tasks:count(filter)
  local total = 0
  for _, task in ipairs(self.items) do
    if not filter or filter(task) then
      total = total + 1
    end
  end
  return total
end

local function format_task(task, width)
  local box = task.done and "[x]" or "[ ]"
  local title = task.title
  if #title > width then
    title = title:sub(1, width - 3) .. "..."
  end
  local tags = table.concat(task.tags, ", ")
  return ("%s %3d  %s  %s"):format(box, task.id, title, tags)
end

function Tasks:print(width)
  for _, task in ipairs(self:sorted()) do
    print(format_task(task, width or 40))
  end
  local open = self:count(function(task) return not task.done end)
  print(("%d open, %d in total"):format(open, #self.items))
end

return Tasks
