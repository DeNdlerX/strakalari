package io.github.dendlerx.strakalari.android;

import android.content.Context;
import android.os.Build;
import android.widget.RemoteViews;

/**
 * Colors of the widgets' list rows, from res/values (light) and
 * res/values-night (dark). Android 12+ looks them up when the home screen
 * draws the row, so switching dark mode recolors it at once, like the
 * widget's own layout; older versions keep the color of the last refresh.
 */
final class WidgetColors {
    private WidgetColors() {}

    static void text(Context context, RemoteViews rv, int viewId, int colorRes) {
        if (Build.VERSION.SDK_INT >= 31) {
            rv.setColorStateList(viewId, "setTextColor", colorRes);
        } else {
            rv.setTextColor(viewId, context.getColor(colorRes));
        }
    }

    static void background(Context context, RemoteViews rv, int viewId, int colorRes) {
        if (Build.VERSION.SDK_INT >= 31) {
            rv.setColor(viewId, "setBackgroundColor", colorRes);
        } else {
            rv.setInt(viewId, "setBackgroundColor", context.getColor(colorRes));
        }
    }
}
