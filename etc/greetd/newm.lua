-- newm for the greeter: nothing but Quickshell. No keys, a program started from one would run before anybody has logged in
greeter_user = "" -- greeter.qml talks to greetd, newm does not need to
panels = { lock = { cmd = false }, launcher = { cmd = false }, bar = { cmd = false }, notifiers = { cmd = false } }
key_bindings = {}
energy = { idle_times = {} }
background = { path = false }
blend_time = 0.3

-- newm ends together with the greeter
on_startup = function()
	newm.spawn("qs -p /etc/greetd/quickshell/greeter.qml; newmctl terminate")
end
