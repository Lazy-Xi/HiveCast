#include "my_application.h"

#include <flutter_linux/flutter_linux.h>
#ifdef GDK_WINDOWING_X11
#include <gdk/gdkx.h>
#endif

#include "flutter/generated_plugin_registrant.h"

struct _MyApplication {
  GtkApplication parent_instance;
  char** dart_entrypoint_arguments;
};

G_DEFINE_TYPE(MyApplication, my_application, GTK_TYPE_APPLICATION)

// A D-Bus tray item can be published even when no panel displays it.
static gboolean has_tray_host() {
  g_autoptr(GDBusConnection) bus =
      g_bus_get_sync(G_BUS_TYPE_SESSION, nullptr, nullptr);
  if (bus == nullptr) return FALSE;
  g_autoptr(GVariant) reply = g_dbus_connection_call_sync(
      bus, "org.kde.StatusNotifierWatcher", "/StatusNotifierWatcher",
      "org.freedesktop.DBus.Properties", "Get",
      g_variant_new("(ss)", "org.kde.StatusNotifierWatcher",
                    "IsStatusNotifierHostRegistered"),
      G_VARIANT_TYPE("(v)"), G_DBUS_CALL_FLAGS_NO_AUTO_START, 500, nullptr,
      nullptr);
  if (reply == nullptr) return FALSE;
  g_autoptr(GVariant) value = nullptr;
  g_variant_get(reply, "(v)", &value);
  return g_variant_is_of_type(value, G_VARIANT_TYPE_BOOLEAN) &&
         g_variant_get_boolean(value);
}

// X11 only. Never replace a missing window with a root-window crop.
static FlValue* source_preview(GtkWindow* host, FlValue* args) {
#ifdef GDK_WINDOWING_X11
  GdkDisplay* display = gtk_widget_get_display(GTK_WIDGET(host));
  if (!GDK_IS_X11_DISPLAY(display)) return nullptr;
  const gint64 id = fl_value_get_int(fl_value_lookup_string(args, "id"));
  const bool window = fl_value_get_bool(fl_value_lookup_string(args, "window"));
  GdkRectangle rect{};
  g_autoptr(GdkWindow) target = nullptr;
  gdk_x11_display_error_trap_push(display);
  if (window) {
    GdkWindow* own = gtk_widget_get_window(GTK_WIDGET(host));
    if (own && static_cast<gint64>(GDK_WINDOW_XID(own)) != id) {
      target = gdk_x11_window_foreign_new_for_display(display, id);
      if (target && gdk_window_is_viewable(target)) {
        rect.width = gdk_window_get_width(target);
        rect.height = gdk_window_get_height(target);
      }
    }
  } else {
    target = GDK_WINDOW(g_object_ref(gdk_get_default_root_window()));
    if (id == 0 && gdk_display_get_n_monitors(display) == 1) {
      rect.width = gdk_window_get_width(target);
      rect.height = gdk_window_get_height(target);
    } else if (id >= 0 && id < gdk_display_get_n_monitors(display)) {
      gdk_monitor_get_geometry(gdk_display_get_monitor(display, id), &rect);
    }
  }
  g_autoptr(GdkPixbuf) pixels = nullptr;
  if (target && rect.width > 0 && rect.height > 0 &&
      static_cast<gint64>(rect.width) * rect.height <= 64000000) {
    pixels = gdk_pixbuf_get_from_window(target, rect.x, rect.y, rect.width, rect.height);
  }
  if (gdk_x11_display_error_trap_pop(display) != 0 || !pixels) return nullptr;
  const double ratio = MIN(480.0 / rect.width, 270.0 / rect.height);
  g_autoptr(GdkPixbuf) small = gdk_pixbuf_scale_simple(
      pixels, MAX(1, static_cast<int>(rect.width * ratio)),
      MAX(1, static_cast<int>(rect.height * ratio)), GDK_INTERP_BILINEAR);
  g_autofree gchar* png = nullptr;
  gsize length = 0;
  if (small && gdk_pixbuf_save_to_buffer(small, &png, &length, "png", nullptr, nullptr))
    return fl_value_new_uint8_list(reinterpret_cast<const uint8_t*>(png), length);
#endif
  return nullptr;
}

static void handle_window_method(FlMethodChannel*, FlMethodCall* call,
                                 gpointer window) {
  if (g_strcmp0(fl_method_call_get_name(call), "getHandle") == 0) {
    g_autoptr(FlValue) handle =
        fl_value_new_int(reinterpret_cast<gintptr>(window));
    fl_method_call_respond_success(call, handle, nullptr);
  } else if (g_strcmp0(fl_method_call_get_name(call), "getSourceWindowId") == 0) {
    g_autoptr(FlValue) xid = nullptr;
#ifdef GDK_WINDOWING_X11
    GdkWindow* native = gtk_widget_get_window(GTK_WIDGET(window));
    if (native && GDK_IS_X11_WINDOW(native))
      xid = fl_value_new_int(GDK_WINDOW_XID(native));
#endif
    fl_method_call_respond_success(call, xid, nullptr);
  } else if (g_strcmp0(fl_method_call_get_name(call), "sourcePreview") == 0) {
    g_autoptr(FlValue) preview = source_preview(GTK_WINDOW(window), fl_method_call_get_args(call));
    fl_method_call_respond_success(call, preview, nullptr);
  } else if (g_strcmp0(fl_method_call_get_name(call), "hasTrayHost") == 0) {
    g_autoptr(FlValue) present = fl_value_new_bool(has_tray_host());
    fl_method_call_respond_success(call, present, nullptr);
  } else {
    fl_method_call_respond_not_implemented(call, nullptr);
  }
}

// Called when first Flutter frame received.
static void first_frame_cb(MyApplication* self, FlView* view) {
  gtk_widget_show(gtk_widget_get_toplevel(GTK_WIDGET(view)));
}

// Implements GApplication::activate.
static void my_application_activate(GApplication* application) {
  MyApplication* self = MY_APPLICATION(application);

  GtkWindow* window =
      GTK_WINDOW(gtk_application_window_new(GTK_APPLICATION(application)));
  gtk_window_set_default_size(window, 760, 520);

  gtk_window_set_title(window, "HiveCast");
  g_autofree gchar* executable = g_file_read_link("/proc/self/exe", nullptr);
  if (executable != nullptr) {
    g_autofree gchar* directory = g_path_get_dirname(executable);
    g_autofree gchar* icon = g_build_filename(
        directory, "data", "flutter_assets", "assets", "brand", "hivecast.png",
        nullptr);
    gtk_window_set_icon_from_file(window, icon, nullptr);
  }

  g_autoptr(FlDartProject) project = fl_dart_project_new();
  fl_dart_project_set_dart_entrypoint_arguments(
      project, self->dart_entrypoint_arguments);

  FlView* view = fl_view_new(project);
  GdkRGBA background_color;
  // Background defaults to black, override it here if necessary, e.g. #00000000
  // for transparent.
  gdk_rgba_parse(&background_color, "#000000");
  fl_view_set_background_color(view, &background_color);
  gtk_widget_show(GTK_WIDGET(view));
  gtk_container_add(GTK_CONTAINER(window), GTK_WIDGET(view));

  // Show the window when Flutter renders.
  // Requires the view to be realized so we can start rendering.
  g_signal_connect_swapped(view, "first-frame", G_CALLBACK(first_frame_cb),
                           self);
  gtk_widget_realize(GTK_WIDGET(view));

  fl_register_plugins(FL_PLUGIN_REGISTRY(view));
  g_autoptr(FlStandardMethodCodec) codec = fl_standard_method_codec_new();
  g_autoptr(FlMethodChannel) channel = fl_method_channel_new(
      fl_engine_get_binary_messenger(fl_view_get_engine(view)),
      "hivecast/window", FL_METHOD_CODEC(codec));
  fl_method_channel_set_method_call_handler(channel, handle_window_method,
                                           window, nullptr);

  gtk_widget_grab_focus(GTK_WIDGET(view));
}

// Implements GApplication::local_command_line.
static gboolean my_application_local_command_line(GApplication* application,
                                                  gchar*** arguments,
                                                  int* exit_status) {
  MyApplication* self = MY_APPLICATION(application);
  // Strip out the first argument as it is the binary name.
  self->dart_entrypoint_arguments = g_strdupv(*arguments + 1);

  g_autoptr(GError) error = nullptr;
  if (!g_application_register(application, nullptr, &error)) {
    g_warning("Failed to register: %s", error->message);
    *exit_status = 1;
    return TRUE;
  }

  g_application_activate(application);
  *exit_status = 0;

  return TRUE;
}

// Implements GApplication::startup.
static void my_application_startup(GApplication* application) {
  // MyApplication* self = MY_APPLICATION(object);

  // Perform any actions required at application startup.

  G_APPLICATION_CLASS(my_application_parent_class)->startup(application);
}

// Implements GApplication::shutdown.
static void my_application_shutdown(GApplication* application) {
  // MyApplication* self = MY_APPLICATION(object);

  // Perform any actions required at application shutdown.

  G_APPLICATION_CLASS(my_application_parent_class)->shutdown(application);
}

// Implements GObject::dispose.
static void my_application_dispose(GObject* object) {
  MyApplication* self = MY_APPLICATION(object);
  g_clear_pointer(&self->dart_entrypoint_arguments, g_strfreev);
  G_OBJECT_CLASS(my_application_parent_class)->dispose(object);
}

static void my_application_class_init(MyApplicationClass* klass) {
  G_APPLICATION_CLASS(klass)->activate = my_application_activate;
  G_APPLICATION_CLASS(klass)->local_command_line =
      my_application_local_command_line;
  G_APPLICATION_CLASS(klass)->startup = my_application_startup;
  G_APPLICATION_CLASS(klass)->shutdown = my_application_shutdown;
  G_OBJECT_CLASS(klass)->dispose = my_application_dispose;
}

static void my_application_init(MyApplication* self) {}

MyApplication* my_application_new() {
  // Set the program name to the application ID, which helps various systems
  // like GTK and desktop environments map this running application to its
  // corresponding .desktop file. This ensures better integration by allowing
  // the application to be recognized beyond its binary name.
  g_set_prgname(APPLICATION_ID);

  return MY_APPLICATION(g_object_new(my_application_get_type(),
                                     "application-id", APPLICATION_ID, "flags",
                                     G_APPLICATION_NON_UNIQUE, nullptr));
}
