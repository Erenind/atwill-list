#include "my_application.h"

#include <flutter_linux/flutter_linux.h>
#include <gtk/gtk.h>

#include "flutter/generated_plugin_registrant.h"

struct _MyApplication {
  GtkApplication parent_instance;
  char** dart_entrypoint_arguments;
};

G_DEFINE_TYPE(MyApplication, my_application, GTK_TYPE_APPLICATION)

static void file_dialog_channel_destroy(gpointer data) {
  g_object_unref(data);
}

static void set_window_icon(GtkWindow* window) {
  g_autofree gchar* executable_path = g_file_read_link("/proc/self/exe", nullptr);
  if (executable_path == nullptr) {
    return;
  }

  g_autofree gchar* executable_directory =
      g_path_get_dirname(executable_path);
  g_autofree gchar* icon_path = g_build_filename(
      executable_directory, "data", "app_icon.png", nullptr);
  g_autoptr(GError) error = nullptr;
  GdkPixbuf* icon = gdk_pixbuf_new_from_file(icon_path, &error);
  if (icon == nullptr) {
    g_debug("Unable to load application icon: %s", error->message);
    return;
  }

  gtk_window_set_icon(window, icon);
  g_object_unref(icon);
}

static void save_csv_method_call(FlMethodCall* method_call,
                                 GtkWindow* window) {
  g_autofree gchar* suggested_name = g_strdup("atwill-list.csv");
  FlValue* arguments = fl_method_call_get_args(method_call);
  if (arguments != nullptr &&
      fl_value_get_type(arguments) == FL_VALUE_TYPE_MAP) {
    FlValue* value = fl_value_lookup_string(arguments, "suggestedName");
    if (value != nullptr &&
        fl_value_get_type(value) == FL_VALUE_TYPE_STRING) {
      const gchar* requested_name = fl_value_get_string(value);
      if (requested_name != nullptr && *requested_name != '\0') {
        g_free(suggested_name);
        suggested_name = g_strdup(requested_name);
      }
    }
  }

  GtkFileChooserNative* dialog = gtk_file_chooser_native_new(
      "导出 CSV", window, GTK_FILE_CHOOSER_ACTION_SAVE, "保存", "取消");
  gtk_file_chooser_set_do_overwrite_confirmation(
      GTK_FILE_CHOOSER(dialog), TRUE);
  gtk_file_chooser_set_current_name(GTK_FILE_CHOOSER(dialog), suggested_name);

  GtkFileFilter* filter = gtk_file_filter_new();
  gtk_file_filter_set_name(filter, "CSV 文件");
  gtk_file_filter_add_pattern(filter, "*.csv");
  gtk_file_filter_add_pattern(filter, "*.CSV");
  gtk_file_chooser_add_filter(GTK_FILE_CHOOSER(dialog), filter);

  const gint dialog_response =
      gtk_native_dialog_run(GTK_NATIVE_DIALOG(dialog));
  g_autofree gchar* selected_path = nullptr;
  if (dialog_response == GTK_RESPONSE_ACCEPT) {
    selected_path =
        gtk_file_chooser_get_filename(GTK_FILE_CHOOSER(dialog));
  }
  g_object_unref(dialog);

  g_autoptr(FlValue) result = selected_path == nullptr
                                  ? fl_value_new_null()
                                  : fl_value_new_string(selected_path);
  g_autoptr(FlMethodResponse) method_response = FL_METHOD_RESPONSE(
      fl_method_success_response_new(result));
  g_autoptr(GError) error = nullptr;
  if (!fl_method_call_respond(method_call, method_response, &error)) {
    g_warning("Failed to send method response: %s", error->message);
  }
}

static void pick_images_method_call(FlMethodCall* method_call,
                                    GtkWindow* window) {
  GtkFileChooserNative* dialog = gtk_file_chooser_native_new(
      "添加图片", window, GTK_FILE_CHOOSER_ACTION_OPEN, "选择", "取消");
  gtk_file_chooser_set_select_multiple(GTK_FILE_CHOOSER(dialog), TRUE);

  GtkFileFilter* filter = gtk_file_filter_new();
  gtk_file_filter_set_name(filter, "图片（JPEG、PNG、WebP）");
  const gchar* patterns[] = {
      "*.jpg", "*.JPG", "*.jpeg", "*.JPEG",
      "*.png", "*.PNG", "*.webp", "*.WEBP",
  };
  for (guint index = 0; index < G_N_ELEMENTS(patterns); index++) {
    gtk_file_filter_add_pattern(filter, patterns[index]);
  }
  gtk_file_chooser_add_filter(GTK_FILE_CHOOSER(dialog), filter);

  const gint dialog_response =
      gtk_native_dialog_run(GTK_NATIVE_DIALOG(dialog));
  g_autoptr(FlValue) result = fl_value_new_list();
  if (dialog_response == GTK_RESPONSE_ACCEPT) {
    GSList* selected_paths =
        gtk_file_chooser_get_filenames(GTK_FILE_CHOOSER(dialog));
    for (GSList* item = selected_paths; item != nullptr; item = item->next) {
      fl_value_append_take(
          result, fl_value_new_string(static_cast<gchar*>(item->data)));
    }
    g_slist_free_full(selected_paths, g_free);
  }
  g_object_unref(dialog);

  g_autoptr(FlMethodResponse) method_response = FL_METHOD_RESPONSE(
      fl_method_success_response_new(result));
  g_autoptr(GError) error = nullptr;
  if (!fl_method_call_respond(method_call, method_response, &error)) {
    g_warning("Failed to send method response: %s", error->message);
  }
}

static void file_dialog_method_call_cb(FlMethodChannel* channel,
                                       FlMethodCall* method_call,
                                       gpointer user_data) {
  const gchar* method_name = fl_method_call_get_name(method_call);
  GtkWindow* window = GTK_WINDOW(user_data);
  if (g_strcmp0(method_name, "saveCsv") == 0) {
    save_csv_method_call(method_call, window);
    return;
  }
  if (g_strcmp0(method_name, "pickImages") == 0) {
    pick_images_method_call(method_call, window);
    return;
  }

  g_autoptr(GError) error = nullptr;
  if (!fl_method_call_respond_not_implemented(method_call, &error)) {
    g_warning("Failed to send method response: %s", error->message);
  }
}

static void install_file_dialog_channel(FlView* view, GtkWindow* window) {
  g_autoptr(FlStandardMethodCodec) codec =
      fl_standard_method_codec_new();
  FlMethodChannel* channel = fl_method_channel_new(
      fl_engine_get_binary_messenger(fl_view_get_engine(view)),
      "com.atwill.list/file_dialog", FL_METHOD_CODEC(codec));
  fl_method_channel_set_method_call_handler(
      channel, file_dialog_method_call_cb, window, nullptr);
  g_object_set_data_full(G_OBJECT(view), "file-dialog-channel", channel,
                         file_dialog_channel_destroy);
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
  set_window_icon(window);

  // If you want to use a header bar, uncomment the following lines.
  // Header bars are commonly used in GNOME based desktop environments and
  // allow additional widgets to be added to the title bar.
  // See https://docs.gtk.org/gtk3/class.HeaderBar.html
  // GtkHeaderBar* header_bar = GTK_HEADER_BAR(gtk_header_bar_new());
  // gtk_widget_show(GTK_WIDGET(header_bar));
  // gtk_header_bar_set_show_close_button(header_bar, TRUE);
  // gtk_window_set_titlebar(window, GTK_WIDGET(header_bar));

  gtk_window_set_title(window, "AtWill");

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
  install_file_dialog_channel(view, window);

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
