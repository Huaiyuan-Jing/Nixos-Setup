#include <gtk/gtk.h>

static void
ember_update (GSettings *settings, const char *key, GtkCssProvider *css)
{
  g_autofree char *scheme = g_settings_get_string (settings, key);
  gboolean light = g_str_equal (scheme, "prefer-light");

  g_object_set (gtk_settings_get_default (),
                "gtk-theme-name", "Adwaita",
                "gtk-application-prefer-dark-theme", !light,
                "gtk-icon-theme-name", light ? "Ember-light" : "Ember-dark", NULL);
  gtk_css_provider_load_from_path (css, light ? "@light@" : "@dark@", NULL);
}

static void
ember_init (GApplication *app)
{
  GSettings *settings = g_settings_new ("org.gnome.desktop.interface");
  GtkCssProvider *css = gtk_css_provider_new ();

  gtk_icon_theme_prepend_search_path (gtk_icon_theme_get_default (), "@icons@");
  gtk_style_context_add_provider_for_screen (gdk_screen_get_default (),
      GTK_STYLE_PROVIDER (css), GTK_STYLE_PROVIDER_PRIORITY_APPLICATION + 1);
  g_object_set_data_full (G_OBJECT (app), "ember-settings", settings, g_object_unref);
  g_signal_connect_object (settings, "changed::color-scheme", G_CALLBACK (ember_update), css, 0);
  ember_update (settings, "color-scheme", css);
  g_object_unref (css);
}
