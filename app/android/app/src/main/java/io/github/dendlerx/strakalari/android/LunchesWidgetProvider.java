package io.github.dendlerx.strakalari.android;

import io.github.dendlerx.strakalari.R;

import android.app.AlarmManager;
import android.app.PendingIntent;
import android.appwidget.AppWidgetManager;
import android.appwidget.AppWidgetProvider;
import android.content.BroadcastReceiver;
import android.content.ComponentName;
import android.content.Context;
import android.content.Intent;
import android.content.IntentFilter;
import android.content.SharedPreferences;
import android.net.Uri;
import android.os.Build;
import android.widget.RemoteViews;

import org.json.JSONArray;
import org.json.JSONObject;

import java.util.ArrayList;
import java.util.Calendar;
import java.util.List;
import java.util.Locale;

/**
 * Home-screen widget displaying the next couple of ordered school lunches.
 *
 * <p>Dart hands over upcoming ordered lunches with ISO dates and each day's
 * lunch-end minute ({@code over}). Filtering out past days / finished today's
 * lunch and labeling "Today" / "Tomorrow" happen here from the phone's clock,
 * with a refresh armed for today's lunch-end time or midnight so the widget
 * stays up to date even while the app is closed.
 */
public class LunchesWidgetProvider extends AppWidgetProvider {
    static final String PREFS = "strakalari_lunches_widget";
    static final String ACTION_REFRESH =
            "io.github.dendlerx.strakalari.android.ACTION_REFRESH_LUNCHES_WIDGET";
    private static final int REQUEST_TICK = 7312;
    private static final int DEFAULT_LIMIT = 5;
    private static final long TICK_WINDOW_MS = 10 * 60 * 1000L;

    private static BroadcastReceiver screenWatcher;

    @Override
    public void onReceive(Context context, Intent intent) {
        super.onReceive(context, intent);
        String action = intent != null ? intent.getAction() : null;
        if (ACTION_REFRESH.equals(action)
                || Intent.ACTION_DATE_CHANGED.equals(action)
                || Intent.ACTION_TIME_CHANGED.equals(action)
                || Intent.ACTION_TIMEZONE_CHANGED.equals(action)) {
            refreshAll(context);
        }
    }

    @Override
    public void onUpdate(Context context, AppWidgetManager mgr, int[] appWidgetIds) {
        for (int widgetId : appWidgetIds) {
            updateWidget(context, mgr, widgetId);
        }
        notifyLegacyList(mgr, appWidgetIds);
        scheduleTick(context);
        watchScreen(context);
    }

    @Override
    public void onDisabled(Context context) {
        AlarmManager alarms = context.getSystemService(AlarmManager.class);
        if (alarms != null) {
            alarms.cancel(tickIntent(context));
        }
    }

    /** Redraws every placed lunches widget and arms the next refresh. */
    public static void refreshAll(Context context) {
        AppWidgetManager mgr = AppWidgetManager.getInstance(context);
        if (mgr == null) {
            return;
        }
        int[] ids = mgr.getAppWidgetIds(new ComponentName(context, LunchesWidgetProvider.class));
        if (ids == null || ids.length == 0) {
            return;
        }
        for (int id : ids) {
            updateWidget(context, mgr, id);
        }
        notifyLegacyList(mgr, ids);
        scheduleTick(context);
        watchScreen(context);
    }

    static void refreshIfOverdue(Context context) {
        if (System.currentTimeMillis() >= prefs(context).getLong("due_at", 0L)) {
            refreshAll(context);
        }
    }

    static void watchScreen(Context context) {
        Context app = context.getApplicationContext();
        synchronized (LunchesWidgetProvider.class) {
            if (screenWatcher != null || app == null) {
                return;
            }
            BroadcastReceiver watcher = new BroadcastReceiver() {
                @Override
                public void onReceive(Context ctx, Intent intent) {
                    refreshIfOverdue(ctx);
                }
            };
            IntentFilter filter = new IntentFilter(Intent.ACTION_SCREEN_ON);
            filter.addAction(Intent.ACTION_USER_PRESENT);
            try {
                if (Build.VERSION.SDK_INT >= 33) {
                    app.registerReceiver(watcher, filter, Context.RECEIVER_NOT_EXPORTED);
                } else {
                    app.registerReceiver(watcher, filter);
                }
                screenWatcher = watcher;
            } catch (RuntimeException ignored) {
                // Best effort: the refresh alarm still runs.
            }
        }
    }

    static void updateWidget(Context context, AppWidgetManager mgr, int widgetId) {
        mgr.updateAppWidget(widgetId, views(context, widgetId));
    }

    /**
     * The widget as it would look now, for the "add widget" previews
     * (Android 12+: the rows travel inside it); null without data yet.
     */
    static RemoteViews preview(Context context) {
        if (Build.VERSION.SDK_INT < 31 || parsePayload(prefs(context)) == null) {
            return null;
        }
        return views(context, AppWidgetManager.INVALID_APPWIDGET_ID);
    }

    @SuppressWarnings("deprecation") // setRemoteAdapter(int, Intent): before Android 12 only
    private static RemoteViews views(Context context, int widgetId) {
        SharedPreferences prefs = prefs(context);
        JSONObject payload = parsePayload(prefs);
        RemoteViews views = new RemoteViews(context.getPackageName(), R.layout.lunches_widget);

        String title = context.getString(R.string.strakalari_lunches_widget_header);
        String empty = context.getString(R.string.strakalari_widget_no_data);
        List<JSONObject> visible = new ArrayList<>();
        if (payload != null) {
            title = payload.optString("title", title);
            empty = payload.optString("empty", empty);
            visible = visibleItems(payload);
        }
        String subtitle = formatCount(payload, visible.size());

        views.setTextViewText(R.id.lunches_widget_title, title);
        views.setTextViewText(R.id.lunches_widget_subtitle, subtitle);
        views.setTextViewText(R.id.lunches_widget_empty, empty);

        WidgetColors colors = new WidgetColors(context, payload);
        colors.cardBackground(views, R.id.lunches_widget_root);
        colors.text(views, R.id.lunches_widget_title, R.color.strakalari_widget_text);
        colors.text(views, R.id.lunches_widget_subtitle, R.color.strakalari_widget_muted);
        colors.text(views, R.id.lunches_widget_empty, R.color.strakalari_widget_muted);

        PendingIntent openLunches = Notifications.openApp(context, "lunches");
        if (openLunches != null) {
            views.setOnClickPendingIntent(R.id.lunches_widget_header, openLunches);
            views.setOnClickPendingIntent(R.id.lunches_widget_empty, openLunches);
            views.setPendingIntentTemplate(R.id.lunches_widget_list, openLunches);
        }

        if (Build.VERSION.SDK_INT >= 31) {
            views.setRemoteAdapter(
                    R.id.lunches_widget_list,
                    LunchesWidgetService.items(context, colors, payload, visible));
        } else {
            Intent svc = new Intent(context, LunchesWidgetService.class);
            svc.putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, widgetId);
            svc.setData(Uri.parse(svc.toUri(Intent.URI_INTENT_SCHEME)));
            views.setRemoteAdapter(R.id.lunches_widget_list, svc);
        }
        views.setEmptyView(R.id.lunches_widget_list, R.id.lunches_widget_empty);
        return views;
    }

    @SuppressWarnings("deprecation")
    private static void notifyLegacyList(AppWidgetManager mgr, int[] ids) {
        if (Build.VERSION.SDK_INT < 31) {
            mgr.notifyAppWidgetViewDataChanged(ids, R.id.lunches_widget_list);
        }
    }

    static SharedPreferences prefs(Context ctx) {
        return ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE);
    }

    static JSONObject parsePayload(SharedPreferences prefs) {
        String raw = prefs.getString("payload", null);
        if (raw == null || raw.isEmpty()) {
            return null;
        }
        try {
            return new JSONObject(raw);
        } catch (Exception ignored) {
            return null;
        }
    }

    /** Upcoming ordered lunches still ahead, capped at the payload's limit. */
    static List<JSONObject> visibleItems(JSONObject payload) {
        List<JSONObject> out = new ArrayList<>();
        if (payload == null) {
            return out;
        }
        JSONArray arr = payload.optJSONArray("items");
        if (arr == null || arr.length() == 0) {
            return out;
        }
        int limit = payload.optInt("limit", DEFAULT_LIMIT);
        if (limit < 1) {
            limit = DEFAULT_LIMIT;
        }
        String today = isoDay(0);
        int nowMin = minuteOfDay();
        for (int i = 0; i < arr.length() && out.size() < limit; i++) {
            JSONObject item = arr.optJSONObject(i);
            if (item == null) {
                continue;
            }
            String iso = item.optString("iso", "");
            if (iso.isEmpty()) {
                continue;
            }
            int cmp = iso.compareTo(today);
            if (cmp < 0) {
                continue;
            }
            if (cmp == 0) {
                int over = item.optInt("over", 15 * 60);
                if (over >= 0 && nowMin >= over) {
                    continue;
                }
            }
            out.add(item);
        }
        return out;
    }

    static String dayLabel(JSONObject payload, JSONObject item) {
        String iso = item.optString("iso", "");
        String day = item.optString("day", iso);
        if (iso.equals(isoDay(0))) {
            String today = payload != null ? payload.optString("today", "Dnes") : "Dnes";
            return today + " · " + day;
        }
        if (iso.equals(isoDay(1))) {
            String tomorrow = payload != null ? payload.optString("tomorrow", "Zítra") : "Zítra";
            return tomorrow + " · " + day;
        }
        return day;
    }

    private static String formatCount(JSONObject payload, int count) {
        if (payload == null || count <= 0) {
            return "";
        }
        String template;
        if (count == 1) {
            template = payload.optString("count_one", "{n}");
        } else if (count >= 2 && count <= 4) {
            template = payload.optString("count_few", "{n}");
        } else {
            template = payload.optString("count_many", "{n}");
        }
        return template.replace("{n}", String.valueOf(count));
    }

    static String isoDay(int offset) {
        Calendar cal = Calendar.getInstance();
        cal.add(Calendar.DAY_OF_YEAR, offset);
        return String.format(Locale.US, "%04d-%02d-%02d", cal.get(Calendar.YEAR),
                cal.get(Calendar.MONTH) + 1, cal.get(Calendar.DAY_OF_MONTH));
    }

    static int minuteOfDay() {
        Calendar cal = Calendar.getInstance();
        return cal.get(Calendar.HOUR_OF_DAY) * 60 + cal.get(Calendar.MINUTE);
    }

    /**
     * Arms a refresh for today's lunch-end time (when today's ordered lunch
     * drops off) or midnight (when "Tomorrow" becomes "Today"), whichever
     * comes first.
     */
    static void scheduleTick(Context ctx) {
        AlarmManager alarms = ctx.getSystemService(AlarmManager.class);
        if (alarms == null) {
            return;
        }
        int nowMin = minuteOfDay();
        int nextMin = -1;
        JSONObject payload = parsePayload(prefs(ctx));
        JSONArray items = payload != null ? payload.optJSONArray("items") : null;
        String today = isoDay(0);
        for (int i = 0; items != null && i < items.length(); i++) {
            JSONObject item = items.optJSONObject(i);
            if (item != null && today.equals(item.optString("iso"))) {
                int over = item.optInt("over", 15 * 60);
                if (over > nowMin && (nextMin < 0 || over < nextMin)) {
                    nextMin = over;
                }
            }
        }
        Calendar cal = Calendar.getInstance();
        cal.set(Calendar.SECOND, 0);
        cal.set(Calendar.MILLISECOND, 0);
        if (nextMin >= 0) {
            cal.set(Calendar.HOUR_OF_DAY, nextMin / 60);
            cal.set(Calendar.MINUTE, nextMin % 60);
        } else {
            cal.set(Calendar.HOUR_OF_DAY, 0);
            cal.set(Calendar.MINUTE, 0);
            cal.add(Calendar.DAY_OF_YEAR, 1);
        }
        long at = cal.getTimeInMillis() + 1000L;
        boolean midnight = nextMin < 0;
        int type = midnight ? AlarmManager.RTC_WAKEUP : AlarmManager.RTC;
        prefs(ctx).edit().putLong("due_at", at).apply();
        PendingIntent op = tickIntent(ctx);
        if (AlarmReceiver.exactAllowed(alarms)) {
            try {
                if (midnight) {
                    alarms.setExactAndAllowWhileIdle(type, at, op);
                } else {
                    alarms.setExact(type, at, op);
                }
                return;
            } catch (SecurityException ignored) {
                // Fall back to windowed alarm below.
            }
        }
        alarms.setWindow(type, at, TICK_WINDOW_MS, op);
    }

    private static PendingIntent tickIntent(Context ctx) {
        Intent intent = new Intent(ACTION_REFRESH);
        intent.setClassName(ctx.getPackageName(), LunchesWidgetProvider.class.getName());
        return PendingIntent.getBroadcast(ctx, REQUEST_TICK, intent,
                PendingIntent.FLAG_IMMUTABLE | PendingIntent.FLAG_UPDATE_CURRENT);
    }
}
