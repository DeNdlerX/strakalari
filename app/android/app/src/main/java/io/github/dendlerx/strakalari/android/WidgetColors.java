package io.github.dendlerx.strakalari.android;

import io.github.dendlerx.strakalari.R;

import android.content.Context;
import android.content.res.Configuration;
import android.os.Build;
import android.widget.RemoteViews;

import org.json.JSONObject;

/**
 * Colors of the widgets, in the app's own theme: the widget data says
 * whether it is dark ("dark"), and every color is then set as a fixed
 * value, so the phone's dark mode changes nothing (the home screen draws
 * layouts and drawables in the phone's mode).
 *
 * <p>Data from before that key follows the phone instead, from res/values
 * (light) and res/values-night (dark): Android 12+ looks those up when the
 * home screen draws, older versions keep the color of the last refresh.
 */
final class WidgetColors {
    private final Context context;
    /** Resolves colors in the app's theme; null to follow the phone. */
    private final Context fixed;
    private final boolean dark;

    WidgetColors(Context context, JSONObject payload) {
        this.context = context;
        if (payload != null && payload.has("dark")) {
            dark = payload.optBoolean("dark", true);
            Configuration cfg = new Configuration(context.getResources().getConfiguration());
            cfg.uiMode = (cfg.uiMode & ~Configuration.UI_MODE_NIGHT_MASK)
                    | (dark ? Configuration.UI_MODE_NIGHT_YES : Configuration.UI_MODE_NIGHT_NO);
            fixed = context.createConfigurationContext(cfg);
        } else {
            dark = false;
            fixed = null;
        }
    }

    void text(RemoteViews rv, int viewId, int colorRes) {
        if (fixed != null) {
            rv.setTextColor(viewId, fixed.getColor(colorRes));
        } else if (Build.VERSION.SDK_INT >= 31) {
            rv.setColorStateList(viewId, "setTextColor", colorRes);
        } else {
            rv.setTextColor(viewId, context.getColor(colorRes));
        }
    }

    void background(RemoteViews rv, int viewId, int colorRes) {
        if (fixed != null) {
            rv.setInt(viewId, "setBackgroundColor", fixed.getColor(colorRes));
        } else if (Build.VERSION.SDK_INT >= 31) {
            rv.setColor(viewId, "setBackgroundColor", colorRes);
        } else {
            rv.setInt(viewId, "setBackgroundColor", context.getColor(colorRes));
        }
    }

    /**
     * A rounded background: {@code phone} follows the phone's mode, the
     * {@code light} and {@code darkRes} variants hold fixed colors.
     */
    void drawable(RemoteViews rv, int viewId, int phone, int light, int darkRes) {
        rv.setInt(viewId, "setBackgroundResource",
                fixed == null ? phone : dark ? darkRes : light);
    }

    /** The card behind a list row; {@code focused} for today's or the running one. */
    void rowBackground(RemoteViews rv, int viewId, boolean focused) {
        if (focused) {
            drawable(rv, viewId, R.drawable.widget_item_focus_bg,
                    R.drawable.widget_item_focus_bg_light, R.drawable.widget_item_focus_bg_dark);
        } else {
            drawable(rv, viewId, R.drawable.widget_item_bg,
                    R.drawable.widget_item_bg_light, R.drawable.widget_item_bg_dark);
        }
    }

    /** The widget's own card. */
    void cardBackground(RemoteViews rv, int viewId) {
        drawable(rv, viewId, R.drawable.widget_bg,
                R.drawable.widget_bg_light, R.drawable.widget_bg_dark);
    }
}
