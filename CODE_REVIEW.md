# DayBloom — December adjustment pass

## Changes in this pass

- Calendar keeps the existing week/month date selector and now supports left/right swipe navigation by one day in Week view.
- Added an “I’m awake — adjust my day” action for today. It compares the actual check-in time with the saved preferred wake time and offers to shift that day's flexible, unfinished blocks. Fixed and completed blocks are left alone. The adjustment is stored as a date-specific activity exception, so recurring templates and future dates are not changed. The action is one-time per day.
- Linked task blocks now show a circular checkbox in Calendar. Checking/unchecking it updates the linked task and block together. Standalone time blocks do not show a checkbox; their existing Mark done action remains.
- Tasks now have a visible overdue count action that opens the Overdue filter. Overdue tasks are marked directly on their cards.
- Removed the Focus Timer screen and its entry points, removed Focus sessions from Progress, and added a database migration that drops the old focus-session history table.
- Task duration and Rescue My Day delay now accept hours and minutes. Stored durations/delays remain total minutes for compatibility with the existing scheduling logic.
- Task duration labels now display as hours/minutes when appropriate.
- Kept the existing Nunito typography, soft palette system, rounded cards, and category colors; added clearer Calendar swipe guidance and more direct overdue navigation.

## Behavior notes

- A time block is labelled “Missed” when its scheduled end time has passed and it has not been marked done. It is a time-status label, not a judgement about the user or a task failure.
- The wake-up adjustment shifts flexible blocks that fit within the day. Blocks that would be pushed past midnight are left unchanged; review the schedule afterward and use Rescue My Day if additional changes are needed.
- The linked-task checkbox is active for today's Calendar date, because task completion state is recorded against the current day.

## Validation

- Source-level checks performed for references to the removed Focus Timer and Focus sessions.
- Confirmed the database schema version is incremented to 13 and includes a migration to drop legacy focus-session records.
- Flutter/Dart SDK is not installed in this environment, so `flutter analyze`, `flutter test`, and an Android APK build could not be run here. Run the included GitHub Actions workflow before installing this build on a device.
