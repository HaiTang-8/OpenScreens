#include <gtk/gtk.h>

// GTK functions that take a format and arguments, which Swift cannot call,
// and casts GTK writes as macros.

static inline GtkAlertDialog *cgtk_alert_dialog_new(const char *message) {
    return gtk_alert_dialog_new("%s", message);
}

static inline GtkWidget *cgtk_widget(gpointer object) { return GTK_WIDGET(object); }
static inline GtkWindow *cgtk_window(gpointer object) { return GTK_WINDOW(object); }
static inline GtkBox *cgtk_box(gpointer object) { return GTK_BOX(object); }
static inline GtkEditable *cgtk_editable(gpointer object) { return GTK_EDITABLE(object); }
static inline GtkDrawingArea *cgtk_drawing_area(gpointer object) { return GTK_DRAWING_AREA(object); }
static inline GtkEventController *cgtk_event_controller(gpointer object) { return GTK_EVENT_CONTROLLER(object); }
static inline GtkGestureSingle *cgtk_gesture_single(gpointer object) { return GTK_GESTURE_SINGLE(object); }
static inline GtkGrid *cgtk_grid(gpointer object) { return GTK_GRID(object); }
static inline GtkEntry *cgtk_entry(gpointer object) { return GTK_ENTRY(object); }
static inline GtkCheckButton *cgtk_check_button(gpointer object) { return GTK_CHECK_BUTTON(object); }
static inline GtkLabel *cgtk_label(gpointer object) { return GTK_LABEL(object); }
static inline GtkButton *cgtk_button(gpointer object) { return GTK_BUTTON(object); }
static inline GtkDropDown *cgtk_drop_down(gpointer object) { return GTK_DROP_DOWN(object); }
static inline GtkOverlay *cgtk_overlay(gpointer object) { return GTK_OVERLAY(object); }
static inline GApplication *cgtk_application(gpointer object) { return G_APPLICATION(object); }
static inline GdkTexture *cgtk_texture(gpointer object) { return GDK_TEXTURE(object); }
