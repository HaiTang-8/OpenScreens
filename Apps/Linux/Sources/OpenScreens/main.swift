import CGtk
import Foundation

let application = gtk_application_new("com.burakgon.openscreens", GApplicationFlags(rawValue: 0))!
gtk_window_set_default_icon_name("com.burakgon.openscreens")
Signal.plain(object(application), "activate") {
    App.keep(ConnectWindow(application: application))
}
let result = g_application_run(cgtk_application(object(application)), CommandLine.argc, CommandLine.unsafeArgv)
g_object_unref(UnsafeMutableRawPointer(application))
exit(result)
