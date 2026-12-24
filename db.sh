# What is in the simulator's Calendar.
DB=$(find ~/Library/Developer/CoreSimulator/Devices/$UDID/data -name Calendar.sqlitedb 2>/dev/null | head -1)
echo "db $DB"
q() { sqlite3 -header "$DB" "$1"; }
q "select ROWID id, summary, datetime(start_date+978307200,'unixepoch') start_utc_or_floating, start_tz, datetime(end_date+978307200,'unixepoch') end, sequence_num, has_recurrences rec, unique_identifier uid, calendar_id cal, hidden, orig_item_id, length(url) urllen, substr(url,-12) urlend, length(description) desclen from CalendarItem where summary like 'Shot%' or summary like 'Order%' order by ROWID"


q "select ROWID, title from Calendar"
echo ---- per event
q "select c.summary, c.unique_identifier uid, c.sequence_num seq, time(c.start_date+978307200,'unixepoch') t, (select group_concat(trigger_interval||'/'||ifnull(type,''),';') from Alarm a where a.calendaritem_owner_id=c.ROWID) alarms, (select group_concat(frequency||'x'||interval,';') from Recurrence r where r.owner_id=c.ROWID) recur, c.entity_type, c.orig_item_id from CalendarItem c where c.summary like 'Shot%' or c.summary like 'Order%' order by c.summary, c.ROWID"
