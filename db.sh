# What is in the simulator's Calendar.
DB=$(find ~/Library/Developer/CoreSimulator/Devices/$UDID/data -name Calendar.sqlitedb 2>/dev/null | head -1)
echo "db $DB"
q() { sqlite3 -header "$DB" "$1"; }
q "select ROWID id, summary, datetime(start_date+978307200,'unixepoch') start_utc_or_floating, start_tz, datetime(end_date+978307200,'unixepoch') end, sequence_num, has_recurrences rec, unique_identifier uid, calendar_id cal, hidden, orig_item_id, length(url) urllen, substr(url,-12) urlend, length(description) desclen from CalendarItem where summary like 'Shot%' or summary like 'Order%' order by ROWID"
q "select owner_id, frequency, interval, count, end_date from Recurrence"
q "select calendaritem_owner_id, trigger_interval, type from Alarm"
q "select ROWID, title from Calendar"
