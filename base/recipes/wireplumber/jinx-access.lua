-- What an application that is closed in may do with sound: play, and record where it has
-- the right to the microphone. It sees what it is connected with and nothing else: no
-- other program, no volume but its own, and it links nothing itself.

log = Log.open_topic ("s-client")

local function manager (records)
  local pm = PermissionManager ()
  pm:set_default_permissions (Perm.NONE)
  pm:set_core_permissions (Perm.RX)
  -- What makes a stream.
  pm:add_interest_match_simple (Perm.R, Interest {
    type = "factory",
    Constraint { "factory.name", "=", "client-node" },
  })
  pm:add_interest_match_simple (Perm.R, Interest {
    type = "node",
    Constraint { "media.class", "=", "Audio/Sink" },
  })
  if records then
    pm:add_interest_match_simple (Perm.R, Interest {
      type = "node",
      Constraint { "media.class", "c", "Audio/Source", "Audio/Source/Virtual" },
    })
  end
  return pm
end

local managers = {
  ["jinx-plays"] = manager (false),
  ["jinx-records"] = manager (true),
}

for name, pm in pairs (managers) do
  pm:activate (Features.ALL, function (_, e)
    if e then log:warning ("no " .. name .. ": " .. tostring (e)) end
  end)
end

-- By the socket, which the sound system writes down and no client can.
SimpleEventHook {
  name = "client/find-jinx-access",
  before = { "client/find-config-access", "client/find-default-access", "client/apply-access" },
  interests = {
    EventInterest { Constraint { "event.type", "=", "select-access" } },
  },
  execute = function (event)
    local client = event:get_subject ()
    local access = client:get_property ("pipewire.access")
    if managers [access] then
      event:set_data ("effective-access", access)
      event:set_data ("permission-manager", managers [access])
    end
  end
}:register ()

-- A node is what it calls itself. One that is no stream would be a speaker that hears
-- what everyone plays, or a microphone; and a stream that records can ask for what the
-- speakers play. Such a node goes before anything is linked to it.
local clients = ObjectManager {
  Interest { type = "client" },
}
clients:activate ()

SimpleEventHook {
  name = "node/refuse-jinx-application",
  before = "node/create-item",
  interests = {
    EventInterest { Constraint { "event.type", "=", "node-added" } },
  },
  execute = function (event)
    local node = event:get_subject ()
    local id = node:get_property ("client.id")
    local client = id and clients:lookup {
      Constraint { "bound-id", "=", id, type = "gobject" },
    }
    local access = client and client:get_property ("pipewire.access")
    if not managers [access] then return end
    local class = node:get_property ("media.class")
    local monitors = node:get_property ("stream.capture.sink")
    if class == "Stream/Output/Audio" then return end
    if class == "Stream/Input/Audio" and access == "jinx-records"
        and (monitors == nil or monitors == "false") then return end
    log:warning (node, string.format ("an application may not have a %s", tostring (class)))
    event:stop_processing ()
    node:request_destroy ()
  end
}:register ()
