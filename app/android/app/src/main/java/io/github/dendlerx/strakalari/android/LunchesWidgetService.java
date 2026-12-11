package io.github.dendlerx.strakalari.android;

import io.github.dendlerx.strakalari.R;

import android.annotation.TargetApi;
import android.content.Context;
import android.content.Intent;
import android.content.SharedPreferences;
import android.view.View;
import android.widget.RemoteViews;
import android.widget.RemoteViewsService;

import org.json.JSONObject;

import java.util.ArrayList;
import java.util.List;

/**
 * List rows of {@link LunchesWidgetProvider}: upcoming ordered lunches.
 * Today's lunch is highlighted with the accent border and bar; Android 12+
 * receives rows inline via {@link #items}, while older versions bind here.
 */
public class LunchesWidgetService extends RemoteViewsService {
    @Override
    public RemoteViewsFactory onGetViewFactory(Intent intent) {
        return new Factory(getApplicationContext());
    }

    private static final class Factory implements RemoteViewsFactory {
        private final Context context;
        private final List<JSONObject> rows = new ArrayList<>();
        private JSONObject payload;
        private WidgetColors colors;

        Factory(Context context) {
            this.context = context;
        }

        @Override
        public void onCreate() {
            loadRows();
        }

        @Override
        public void onDataSetChanged() {
            loadRows();
        }

        @Override
        public void onDestroy() {
            rows.clear();
            payload = null;
        }

        @Override
        public int getCount() {
            return rows.size();
        }

        @Override
        public int getViewTypeCount() {
            return 1;
        }

        @Override
        public RemoteViews getViewAt(int position) {
            if (position < 0 || position >= rows.size()) {
                return null;
            }
            return rowView(context, colors, payload, rows.get(position));
        }

        @Override
        public RemoteViews getLoadingView() {
            return null;
        }

        @Override
        public long getItemId(int position) {
            return position;
        }

        @Override
        public boolean hasStableIds() {
            return false;
        }

        private void loadRows() {
            rows.clear();
            SharedPreferences prefs = LunchesWidgetProvider.prefs(context);
            payload = LunchesWidgetProvider.parsePayload(prefs);
            colors = new WidgetColors(context, payload);
            rows.addAll(LunchesWidgetProvider.visibleItems(payload));
        }
    }

    /** Android 12+: upcoming ordered lunches for {@code RemoteViews.setRemoteAdapter}. */
    @TargetApi(31)
    static RemoteViews.RemoteCollectionItems items(
            Context context, WidgetColors colors, JSONObject payload, List<JSONObject> visible) {
        RemoteViews.RemoteCollectionItems.Builder b =
                new RemoteViews.RemoteCollectionItems.Builder()
                        .setHasStableIds(false)
                        .setViewTypeCount(1);
        for (int i = 0; i < visible.size(); i++) {
            b.addItem(i, rowView(context, colors, payload, visible.get(i)));
        }
        return b.build();
    }

    static RemoteViews rowView(
            Context context, WidgetColors colors, JSONObject payload, JSONObject item) {
        RemoteViews rv = new RemoteViews(
                context.getPackageName(), R.layout.lunches_widget_item);
        boolean isToday = LunchesWidgetProvider.isoDay(0).equals(item.optString("iso", ""));
        String day = LunchesWidgetProvider.dayLabel(payload, item);
        String meal = item.optString("meal", "");
        String soup = item.optString("soup", "");

        colors.rowBackground(rv, R.id.lunches_item_root, isToday);
        colors.background(rv, R.id.lunches_item_bar, isToday
                ? R.color.strakalari_widget_accent : R.color.strakalari_widget_bar_excused);
        rv.setTextViewText(R.id.lunches_item_day, day);
        colors.text(rv, R.id.lunches_item_day, isToday
                ? R.color.strakalari_widget_focus_text : R.color.strakalari_widget_period);
        rv.setTextViewText(R.id.lunches_item_meal, meal);
        colors.text(rv, R.id.lunches_item_meal, R.color.strakalari_widget_text);

        if (!soup.isEmpty()) {
            rv.setTextViewText(R.id.lunches_item_soup, soup);
            colors.text(rv, R.id.lunches_item_soup, R.color.strakalari_widget_muted);
            rv.setViewVisibility(R.id.lunches_item_soup, View.VISIBLE);
        } else {
            rv.setViewVisibility(R.id.lunches_item_soup, View.GONE);
        }

        rv.setOnClickFillInIntent(R.id.lunches_item_root, new Intent());
        return rv;
    }
}
