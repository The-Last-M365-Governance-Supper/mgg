-- Room and equipment report views (which rooms exist and where, how they can be booked, who approves, how much they are booked, what licence
-- their accounts hold, which room lists they are in, and what changed).
-- Reads (their _Current views): Exo_Mailbox, Exo_CalendarProcessing(+Visit), Exo_MailboxPermission, Entra_User, Entra_UserLicense, Entra_License,
--   Place_Room, Place_RoomList, Place_RoomListMember, Place_RoomSchedule, and the setup tables Setup_RoomSetting, Setup_RoomRule, Setup_RoomTimeZone,
--   Setup_RoomLicenceClass. Exo_Mailbox, Exo_CalendarProcessing, Place_Room, Place_RoomListMember and Entra_UserLicense are read again by load for
--   the change view (Room_Change).
-- Feeds: exo-mailboxes, exo-calendar-processing, exo-mailbox-permissions, graph-users, graph-user-licenses, graph-licenses, graph-places,
--   graph-room-schedule. Only exo-mailboxes is needed for a first page; every other feed adds columns and rows.
-- Every landing table and column read here is declared in landing-tables.txt (next to this file): the installer makes each one that no feed has
-- landed yet as an empty table, so every view is readable on a store where no, some or all feeds have run (docs\reports.md).
-- Every key a join uses is a plain column (a lower-cased copy made once inside a CTE) or an indexed column joined with COLLATE NOCASE.
-- A room mailbox is RecipientTypeDetails RoomMailbox, equipment is EquipmentMailbox. Location quality is judged for rooms only: the Places
-- directory holds rooms, not equipment. RoomKey everywhere = the user principal name of the mailbox in lower case.
-- No unit, department or site is derived: the attributes of the room account (department, city, country) are shown as they are.

-- The data date of the pack: the day every count of days is made from (no view of this pack uses the clock). It is the day of the last complete load of the feed
-- the figure comes from, as the other packs count from the load that brought the data, not from the minute somebody opens a page.
--   MailboxDate   the last complete load of exo-mailboxes (the age of a room mailbox)
--   ScheduleDate  the last complete load of graph-room-schedule (days since a room was last booked)
--   AsOfDate      MailboxDate; when exo-mailboxes has no complete load, the newest complete load of any feed this pack reads. Empty when nothing has loaded: a count of days is then empty, never a guess.
DROP VIEW IF EXISTS Room_DataDate;
CREATE VIEW Room_DataDate AS
WITH l AS MATERIALIZED (SELECT Feed, MAX(EndedUtc) AS E FROM Load WHERE Status = 'Complete' AND EndedUtc IS NOT NULL GROUP BY Feed)
SELECT (SELECT date(E) FROM l WHERE Feed = 'exo-mailboxes') AS MailboxDate,
       (SELECT date(E) FROM l WHERE Feed = 'graph-room-schedule') AS ScheduleDate,
       COALESCE((SELECT date(E) FROM l WHERE Feed = 'exo-mailboxes'),
                (SELECT date(MAX(E)) FROM l WHERE Feed IN ('graph-places', 'graph-room-schedule', 'exo-calendar-processing', 'exo-mailbox-permissions', 'exo-mailbox-folder-permissions', 'exo-recipient-permissions', 'graph-users', 'graph-licenses', 'graph-user-licenses'))) AS AsOfDate;

-- Settings, one row, from the setup table Setup_RoomSetting (columns Setting, Value). An empty or missing row means the default.
--   WorkStart, WorkEnd          working hours of a room as HH:MM, local time of the room, for a room whose calendar states none and whose country has no row in Setup_RoomCountryWeek. Default 08:00 and 18:00.
--   WorkDays                    the working days as a list of Mon,Tue,Wed,Thu,Fri,Sat,Sun, for the same rooms. Default Mon,Tue,Wed,Thu,Fri.
--   DefaultUtcOffsetMinutes     local time minus UTC, in minutes, for a room whose time zone is not in Setup_RoomTimeZone. Default 0.
--   LowBelowPercent, HighFromPercent   utilisation bands: under LowBelowPercent (default 10) is Low, from HighFromPercent (default 50) is High, between is Medium.
--   WideWindowDays              a booking window longer than this many days is wide (BOOK-WINDOW). Default 365.
--   LongDurationMinutes         a longest booking longer than this is long (BOOK-DURATION). Default 1440 (the Exchange default of 24 hours).
--   UtilMinDays                 a room is judged (never booked, low use, unused, licensed and never booked) only after at least this many days of data. Default 7.
--   NewRoomGraceDays            a further grace for a new room, in days since the mailbox was created. Not set by default (shown as "not set"); when set, the larger of it and UtilMinDays applies (JudgeMinDays).
--   UnusedDays                  USE-UNUSED: no booking in this many days, judged only once that many days of free/busy data exist (the collector setting daysBack, default 28, must be at least this). Default 90.
--   CapacitySmallMax, CapacityMediumMax   capacity bands: Small up to CapacitySmallMax seats (default 6), Medium up to CapacityMediumMax (default 12), Large above, No capacity when none is known.
--   DemandFullPercent           a half hour is full at a site when at least this share of its rooms with data are busy at once. Default 100 (no room free).
--   SiteMinRooms                a peak figure for a site needs at least this many rooms with data. Default 3.
--   DuplicateNameSimilarity     percent; two rooms of the same site and floor whose names are at least this similar (and carry the same digits) are a possible duplicate, never certain. Default 85.
--   NamePattern                 LOC-NAME: a pattern with * and ?, matched to the display name without regard to case. Not set by default: the rule is then not evaluated.
--   BasicAllowance              LIC-BASIC: how many rooms the free room licence covers. Not set, and no value is asserted here: verify against Microsoft's current terms. The rule is not evaluated without it.
--   RoomLicenceReplacement      the part number of the room licence that would replace a user licence on a room account (its price from Setup_LicencePrice gives the saving of an Oversized seat). Not set by default.
DROP VIEW IF EXISTS Room_Setting;
CREATE VIEW Room_Setting AS
WITH s AS (
SELECT
    COALESCE((SELECT CAST(substr(trim(Value), 1, 2) AS INTEGER) * 60 + CAST(substr(trim(Value), 4, 2) AS INTEGER) FROM Setup_RoomSetting WHERE lower(trim(Setting)) = 'workstart' AND trim(Value) GLOB '[0-9][0-9]:[0-9][0-9]' LIMIT 1), 480) AS WorkStartMin,
    COALESCE((SELECT CAST(substr(trim(Value), 1, 2) AS INTEGER) * 60 + CAST(substr(trim(Value), 4, 2) AS INTEGER) FROM Setup_RoomSetting WHERE lower(trim(Setting)) = 'workend' AND trim(Value) GLOB '[0-9][0-9]:[0-9][0-9]' LIMIT 1), 1080) AS WorkEndMin,
    COALESCE((SELECT CASE WHEN instr(',' || lower(replace(Value, ' ', '')) || ',', ',mon,') > 0 THEN '1' ELSE '0' END || CASE WHEN instr(',' || lower(replace(Value, ' ', '')) || ',', ',tue,') > 0 THEN '1' ELSE '0' END
                     || CASE WHEN instr(',' || lower(replace(Value, ' ', '')) || ',', ',wed,') > 0 THEN '1' ELSE '0' END || CASE WHEN instr(',' || lower(replace(Value, ' ', '')) || ',', ',thu,') > 0 THEN '1' ELSE '0' END
                     || CASE WHEN instr(',' || lower(replace(Value, ' ', '')) || ',', ',fri,') > 0 THEN '1' ELSE '0' END || CASE WHEN instr(',' || lower(replace(Value, ' ', '')) || ',', ',sat,') > 0 THEN '1' ELSE '0' END
                     || CASE WHEN instr(',' || lower(replace(Value, ' ', '')) || ',', ',sun,') > 0 THEN '1' ELSE '0' END
              FROM Setup_RoomSetting WHERE lower(trim(Setting)) = 'workdays' AND trim(Value) <> '' LIMIT 1), '1111100') AS WorkDaysMask,
    COALESCE((SELECT CAST(trim(Value) AS INTEGER) FROM Setup_RoomSetting WHERE lower(trim(Setting)) = 'defaultutcoffsetminutes' AND trim(Value) GLOB '[0-9+-]*' LIMIT 1), 0) AS DefaultUtcOffsetMinutes,
    COALESCE((SELECT CAST(trim(Value) AS INTEGER) FROM Setup_RoomSetting WHERE lower(trim(Setting)) = 'lowbelowpercent' AND trim(Value) GLOB '[0-9]*' LIMIT 1), 10) AS LowBelowPercent,
    COALESCE((SELECT CAST(trim(Value) AS INTEGER) FROM Setup_RoomSetting WHERE lower(trim(Setting)) = 'highfrompercent' AND trim(Value) GLOB '[0-9]*' LIMIT 1), 50) AS HighFromPercent,
    COALESCE((SELECT CAST(trim(Value) AS INTEGER) FROM Setup_RoomSetting WHERE lower(trim(Setting)) = 'widewindowdays' AND trim(Value) GLOB '[0-9]*' LIMIT 1), 365) AS WideWindowDays,
    COALESCE((SELECT CAST(trim(Value) AS INTEGER) FROM Setup_RoomSetting WHERE lower(trim(Setting)) = 'longdurationminutes' AND trim(Value) GLOB '[0-9]*' LIMIT 1), 1440) AS LongDurationMinutes,
    COALESCE((SELECT CAST(trim(Value) AS INTEGER) FROM Setup_RoomSetting WHERE lower(trim(Setting)) = 'utilmindays' AND trim(Value) GLOB '[0-9]*' LIMIT 1), 7) AS UtilMinDays,
    (SELECT CAST(trim(Value) AS INTEGER) FROM Setup_RoomSetting WHERE lower(trim(Setting)) = 'newroomgracedays' AND trim(Value) GLOB '[0-9]*' LIMIT 1) AS NewRoomGraceDays,
    COALESCE((SELECT CAST(trim(Value) AS INTEGER) FROM Setup_RoomSetting WHERE lower(trim(Setting)) = 'unuseddays' AND trim(Value) GLOB '[0-9]*' LIMIT 1), 90) AS UnusedDays,
    COALESCE((SELECT CAST(trim(Value) AS INTEGER) FROM Setup_RoomSetting WHERE lower(trim(Setting)) = 'capacitysmallmax' AND trim(Value) GLOB '[0-9]*' LIMIT 1), 6) AS CapacitySmallMax,
    COALESCE((SELECT CAST(trim(Value) AS INTEGER) FROM Setup_RoomSetting WHERE lower(trim(Setting)) = 'capacitymediummax' AND trim(Value) GLOB '[0-9]*' LIMIT 1), 12) AS CapacityMediumMax,
    COALESCE((SELECT CAST(trim(Value) AS INTEGER) FROM Setup_RoomSetting WHERE lower(trim(Setting)) = 'demandfullpercent' AND trim(Value) GLOB '[0-9]*' LIMIT 1), 100) AS DemandFullPercent,
    COALESCE((SELECT CAST(trim(Value) AS INTEGER) FROM Setup_RoomSetting WHERE lower(trim(Setting)) = 'siteminrooms' AND trim(Value) GLOB '[0-9]*' LIMIT 1), 3) AS SiteMinRooms,
    COALESCE((SELECT CAST(trim(Value) AS INTEGER) FROM Setup_RoomSetting WHERE lower(trim(Setting)) = 'duplicatenamesimilarity' AND trim(Value) GLOB '[0-9]*' LIMIT 1), 85) AS DuplicateNameSimilarity,
    (SELECT NULLIF(trim(Value), '') FROM Setup_RoomSetting WHERE lower(trim(Setting)) = 'namepattern' LIMIT 1) AS NamePattern,
    (SELECT CAST(trim(Value) AS INTEGER) FROM Setup_RoomSetting WHERE lower(trim(Setting)) = 'basicallowance' AND trim(Value) GLOB '[0-9]*' LIMIT 1) AS BasicAllowance,
    (SELECT NULLIF(trim(Value), '') FROM Setup_RoomSetting WHERE lower(trim(Setting)) = 'roomlicencereplacement' LIMIT 1) AS RoomLicenceReplacement)
SELECT s.*,
       CASE WHEN s.NewRoomGraceDays IS NOT NULL AND s.NewRoomGraceDays > s.UtilMinDays THEN s.NewRoomGraceDays ELSE s.UtilMinDays END AS JudgeMinDays,
       COALESCE(CAST(s.NewRoomGraceDays AS TEXT), 'not set') AS NewRoomGraceDaysText, COALESCE(CAST(s.BasicAllowance AS TEXT), 'not set') AS BasicAllowanceText,
       COALESCE(s.NamePattern, 'not set') AS NamePatternText, COALESCE(s.RoomLicenceReplacement, 'not set') AS RoomLicenceReplacementText
FROM s;

-- The rules, one row each (40), with the effective switch and priority. A rule has a default priority (1 high, 2 medium, 3 low); the setup table
-- Setup_RoomRule (Rule, Enabled, Priority) switches a rule off (Enabled 0, false, no or off) or gives it another priority (1, 2 or 3). A rule with
-- no row there keeps its default and is on. Room_Action lists only the rules that are on, at the effective priority.
--   Meaning   one line for the Indicators page. The state of each rule (Evaluated, Not collected, Setting not set) is in Room_RuleState.
--   LIC-OVERSIZED (was LIC-RECLAIM, renamed before any finding history existed): a user licence on a room account.
DROP VIEW IF EXISTS Room_Rule;
CREATE VIEW Room_Rule AS
WITH r(Rule, Area, Title, DefaultPriority, Meaning) AS (VALUES
    ('LOC-CAPACITY',       'Location', 'Room has no capacity',                                         3, 'Neither the Places entry nor the mailbox says how many seats the room has.'),
    ('LOC-BUILDING',       'Location', 'Room has no building',                                         3, 'The Places entry of the room has no building.'),
    ('LOC-FLOOR',          'Location', 'Room has no floor',                                            3, 'The Places entry of the room has no floor number and no floor label.'),
    ('LOC-CITY',           'Location', 'Room has no city',                                             3, 'No city in the Places address or on the room account.'),
    ('LOC-COUNTRY',        'Location', 'Room has no country',                                          3, 'No country in the Places address or on the room account.'),
    ('LOC-NOPLACE',        'Location', 'Room is not in the Places directory',                          2, 'The Places directory holds rooms and this mailbox is not one of them.'),
    ('LOC-NOLIST',         'Location', 'Room is in no room list',                                      3, 'The tenant has room lists and this room is in none of them.'),
    ('LIST-EMPTY',         'Location', 'Room list has no room',                                        3, 'A room list with no member.'),
    ('LOC-NAME',           'Location', 'Room name breaks the naming convention',                       3, 'The display name does not match the naming pattern for room names (judged only when a pattern is set).'),
    ('BOOK-MANUAL',        'Booking',  'Mailbox does not process booking requests',                    2, 'The mailbox does not accept booking requests by itself: nobody answers them.'),
    ('BOOK-NOBODY',        'Booking',  'Nobody can book the room',                                     1, 'No booking path leads to an answer: nobody may book, or the only path is approval and no approver works.'),
    ('BOOK-NOAPPROVER',    'Booking',  'Booking requests have no approver',                            1, 'Requests go to approvers and the room has none.'),
    ('BOOK-APPR-DISABLED', 'Booking',  'An approver account is disabled',                              2, 'At least one approver has a disabled account.'),
    ('BOOK-APPR-GONE',     'Booking',  'An approver does not exist any more',                          2, 'At least one approver was deleted or cannot be found.'),
    ('BOOK-APPR-ONLYDISABLED', 'Booking', 'Every approver of the room is a disabled or missing account', 1, 'The room has approvers and none of them works: until one is named no request is answered.'),
    ('BOOK-CONFLICTS',     'Booking',  'The room accepts double bookings',                             2, 'The room accepts bookings that overlap another one.'),
    ('BOOK-WINDOW',        'Booking',  'Booking window is very wide',                                  3, 'People can book further ahead than the wide-window limit of the settings.'),
    ('BOOK-DURATION',      'Booking',  'Longest booking is very long',                                 3, 'A booking may last longer than the long-booking limit of the settings.'),
    ('BOOK-OUTSIDERS',     'Booking',  'Room is open to people outside the organisation',              2, 'The room processes meeting messages from outside and accepts everyone without approval.'),
    ('BOOK-SUBJECT',       'Booking',  'Room keeps meeting subjects readable by everyone',             2, 'The room keeps the subject of a booking and the Default calendar permission lets everyone read it.'),
    ('BOOK-RECURRING',     'Booking',  'A recurring series may run without an end date',               3, 'Recurring meetings are allowed and the scheduling horizon is not enforced.'),
    ('ACC-FULL',           'Access',   'Someone has full access to the room mailbox',                  2, 'A person or group holds Full Access to the room mailbox; calendar delegates are the designed way.'),
    ('ACC-SELF',           'Access',   'The room organises entries in its own calendar',               2, 'Entries organised by the room itself (needs the organiser count of calendar entries).'),
    ('ACC-SELF-OPEN',      'Access',   'The room organises recurring entries with no end date',        1, 'Recurring entries organised by the room with no end (needs the organiser count of calendar entries).'),
    ('ACC-SENDAS',         'Access',   'Someone may send as the room',                                 3, 'A Send As entry on the room mailbox that is not the mailbox itself.'),
    ('LIC-OVERSIZED',      'Licence',  'A user licence on a room account',                             2, 'The room account holds a user licence; a room needs none for booking, and a device needs a room licence.'),
    ('LIC-DEAD',           'Licence',  'A licence that only works for a person who signs in, on an account that cannot sign in', 2, 'A licence the customer class table marks Person, on a room account that cannot sign in: paid in full, does nothing.'),
    ('LIC-NODEVICE',       'Licence',  'The room holds a room licence and has no device',              2, 'A room licence on a room with no device (needs the Teams Rooms device feed).'),
    ('LIC-UNDER',          'Licence',  'A device is linked to the room and the room account has no room licence', 2, 'An unmet need: a device without a room licence (needs the Teams Rooms device feed).'),
    ('LIC-BASIC',          'Licence',  'The Basic allowance is not used up while Pro licences are held', 3, 'Rooms with a Basic licence are fewer than the number of rooms the free room licence covers (set in the settings) while rooms hold Pro.'),
    ('DEV-UNLINKED',       'Device',   'A device is not linked to a room',                             2, 'A Teams Rooms device with no room (needs the Teams Rooms device feed).'),
    ('DEV-HEALTH',         'Device',   'The device of the room is not healthy',                        2, 'The device reports a bad state (needs the Teams Rooms device feed).'),
    ('USE-NEVER',          'Use',      'Room was never booked in the free/busy window',                2, 'No busy slot in the whole window, once the room has enough days of data to be judged.'),
    ('USE-LOW',            'Use',      'Room is booked very little',                                   3, 'Booked under the low-use limit of its working hours (set in the settings), but booked at least once.'),
    ('USE-LICENSED-NEVER', 'Use',      'A licensed room is never booked in the window',                2, 'A room whose account holds a licence shows no booking in the window.'),
    ('USE-UNUSED',         'Use',      'Room has no booking for a long time',                          2, 'No booking for the number of days set as unused; judged only once that many days of data exist.'),
    ('USE-NOTEAMS',        'Use',      'Booked, but the device account shows no Teams activity',       3, 'A signal, not proof (needs Teams usage of the room account per day).'),
    ('WEEK-UNKNOWN',       'Use',      'The working week or time zone of the room is not known',       3, 'The room states no working week and its country has none, or its time zone is not in the time zone table: the default week or offset is used.'),
    ('DUP-CANDIDATE',      'Cleanup',  'Two mailboxes look like one physical room',                    3, 'Same site and floor, near-identical name: Check first, never merged.'),
    ('HIDDEN-LICENSED',    'Cleanup',  'The room is hidden from the address list and holds a licence', 2, 'HiddenFromAddressListsEnabled is on and the account holds a licence.'))
SELECT r.Rule, r.Area, r.Title, r.DefaultPriority, r.Meaning,
       COALESCE((SELECT CASE WHEN lower(trim(s.Enabled)) IN ('0', 'false', 'no', 'off') THEN 0 ELSE 1 END FROM Setup_RoomRule s WHERE upper(trim(s.Rule)) = r.Rule LIMIT 1), 1) AS Enabled,
       COALESCE((SELECT CAST(trim(s.Priority) AS INTEGER) FROM Setup_RoomRule s WHERE upper(trim(s.Rule)) = r.Rule AND trim(s.Priority) IN ('1', '2', '3') LIMIT 1), r.DefaultPriority) AS Priority,
       CASE WHEN COALESCE((SELECT CASE WHEN lower(trim(s.Enabled)) IN ('0', 'false', 'no', 'off') THEN 0 ELSE 1 END FROM Setup_RoomRule s WHERE upper(trim(s.Rule)) = r.Rule LIMIT 1), 1) = 0 THEN 'Off'
            WHEN (SELECT lower(trim(s.Enabled)) FROM Setup_RoomRule s WHERE upper(trim(s.Rule)) = r.Rule LIMIT 1) = 'observe' THEN 'Observe' WHEN (SELECT lower(trim(s.Enabled)) FROM Setup_RoomRule s WHERE upper(trim(s.Rule)) = r.Rule LIMIT 1) IN ('1', 'yes', 'true', 'on') THEN 'On' WHEN r.Rule IN () THEN 'Observe' ELSE 'On' END AS Mode      -- On, Observe or Off. Rules that start in observe when the setup table has no row: list them in IN ()
FROM r;

-- The state of every rule: whether the data it needs is there. One row per rule of Room_Rule (a separate view, so that Room_Rule, which the engine reads for every rule title and mode of every page, stays light).
--   Evaluated      the data it needs is collected.
--   Not collected  the feed it needs has not landed, or does not exist yet: Teams Rooms devices (LIC-NODEVICE, LIC-UNDER, DEV-UNLINKED, DEV-HEALTH), the organiser count of calendar entries (ACC-SELF, ACC-SELF-OPEN, which would need a
--                  read of calendar events), Teams usage of the room account (USE-NOTEAMS); and, as long as the feed has read no mailbox, the calendar folder permission feed (BOOK-SUBJECT), the mailbox permission
--                  feed (ACC-FULL) and the Send As feed (ACC-SENDAS).
--   Setting not set  NamePattern (LOC-NAME) or BasicAllowance (LIC-BASIC) is not set.
--   A rule that is not evaluated has no rows in Room_ActionAll and is listed here, never silently absent. StateReason says in words what is missing.
DROP VIEW IF EXISTS Room_RuleState;
CREATE VIEW Room_RuleState AS
WITH n(Rule, Needs) AS (VALUES
    ('LOC-NAME', 'namepattern'),
    ('LOC-BUILDING', 'places'), ('LOC-FLOOR', 'places'), ('LOC-NOPLACE', 'places'), ('DUP-CANDIDATE', 'places'),
    ('LOC-NOLIST', 'lists'), ('LIST-EMPTY', 'lists'),
    ('BOOK-MANUAL', 'cal'), ('BOOK-NOBODY', 'cal'), ('BOOK-NOAPPROVER', 'cal'), ('BOOK-APPR-DISABLED', 'cal'), ('BOOK-APPR-GONE', 'cal'),
    ('BOOK-APPR-ONLYDISABLED', 'cal'), ('BOOK-CONFLICTS', 'cal'), ('BOOK-WINDOW', 'cal'), ('BOOK-DURATION', 'cal'), ('BOOK-OUTSIDERS', 'cal'), ('BOOK-RECURRING', 'cal'),
    ('USE-NEVER', 'sched'), ('USE-LOW', 'sched'), ('USE-LICENSED-NEVER', 'sched'), ('USE-UNUSED', 'sched'),
    ('BOOK-SUBJECT', 'folder'),
    ('ACC-FULL', 'mbxperm'),
    ('ACC-SELF', 'organiser'),
    ('ACC-SELF-OPEN', 'organiser'),
    ('ACC-SENDAS', 'sendas'),
    ('LIC-NODEVICE', 'devices'),
    ('LIC-UNDER', 'devices'),
    ('LIC-BASIC', 'basic'),
    ('DEV-UNLINKED', 'devices'),
    ('DEV-HEALTH', 'devices'),
    ('USE-NOTEAMS', 'teams')),
     fs AS MATERIALIZED (SELECT EXISTS (SELECT 1 FROM Exo_FolderPermissionVisit_Current) AS Fold, EXISTS (SELECT 1 FROM Exo_MailboxPermissionVisit_Current) AS Mbx,
                                EXISTS (SELECT 1 FROM Exo_RecipientPermission_Current) AS Snd, EXISTS (SELECT 1 FROM Exo_CalendarProcessing_Current) AS Cal, EXISTS (SELECT 1 FROM Place_Room_Current) AS Plc, EXISTS (SELECT 1 FROM Place_RoomList_Current) AS Lst, (EXISTS (SELECT 1 FROM Place_RoomSchedule_Current) OR EXISTS (SELECT 1 FROM Place_RoomScheduleVisit_Current)) AS Sch, (SELECT NamePattern IS NOT NULL FROM Room_Setting) AS Pat, (SELECT BasicAllowance IS NOT NULL FROM Room_Setting) AS Bas)
SELECT r.Rule, r.Area, r.Title, r.Meaning, r.Enabled, r.Priority, r.Mode,
       CASE COALESCE(n.Needs, 'ok')
            WHEN 'ok' THEN 'Evaluated'
            WHEN 'devices' THEN 'Not collected' WHEN 'organiser' THEN 'Not collected' WHEN 'teams' THEN 'Not collected'
            WHEN 'cal' THEN CASE WHEN fs.Cal THEN 'Evaluated' ELSE 'Not collected' END WHEN 'places' THEN CASE WHEN fs.Plc THEN 'Evaluated' ELSE 'Not collected' END WHEN 'lists' THEN CASE WHEN fs.Lst THEN 'Evaluated' ELSE 'Not collected' END WHEN 'sched' THEN CASE WHEN fs.Sch THEN 'Evaluated' ELSE 'Not collected' END WHEN 'folder' THEN CASE WHEN fs.Fold AND fs.Cal THEN 'Evaluated' ELSE 'Not collected' END
            WHEN 'mbxperm' THEN CASE WHEN fs.Mbx THEN 'Evaluated' ELSE 'Not collected' END
            WHEN 'sendas' THEN CASE WHEN fs.Snd THEN 'Evaluated' ELSE 'Not collected' END
            WHEN 'namepattern' THEN CASE WHEN fs.Pat THEN 'Evaluated' ELSE 'Setting not set' END
            WHEN 'basic' THEN CASE WHEN fs.Bas THEN 'Evaluated' ELSE 'Setting not set' END
            ELSE 'Evaluated' END AS State,
       CASE COALESCE(n.Needs, 'ok')
            WHEN 'ok' THEN 'The data is collected.'
            WHEN 'devices' THEN 'Teams Rooms devices are not collected (no feed yet).' WHEN 'organiser' THEN 'The organiser count of calendar entries is not collected (no read of calendar events).'
            WHEN 'teams' THEN 'Teams usage per room account and day is not collected.'
            WHEN 'cal' THEN CASE WHEN fs.Cal THEN 'The calendar processing feed has read rooms.' ELSE 'The calendar processing feed (exo-calendar-processing) has not read any mailbox.' END WHEN 'places' THEN CASE WHEN fs.Plc THEN 'The Places feed has landed.' ELSE 'The Places feed (graph-places) has not landed.' END WHEN 'lists' THEN CASE WHEN fs.Lst THEN 'The room lists have landed.' ELSE 'No room list has landed (graph-places).' END WHEN 'sched' THEN CASE WHEN fs.Sch THEN 'The free/busy feed has read rooms.' ELSE 'The free/busy feed (graph-room-schedule) has not read any room.' END
            WHEN 'folder' THEN CASE WHEN fs.Fold AND fs.Cal THEN 'The calendar folder permission feed has read rooms.' ELSE 'The folder permission feed (exo-mailbox-folder-permissions, folderTypes Calendar) has not read any mailbox.' END
            WHEN 'mbxperm' THEN CASE WHEN fs.Mbx THEN 'The mailbox permission feed has read rooms.' ELSE 'The mailbox permission feed (exo-mailbox-permissions) has not read any mailbox.' END
            WHEN 'sendas' THEN CASE WHEN fs.Snd THEN 'The Send As feed has landed.' ELSE 'The Send As feed (exo-recipient-permissions) has not landed.' END
            WHEN 'namepattern' THEN CASE WHEN fs.Pat THEN 'A naming pattern is set.' ELSE 'No naming pattern is set.' END
            WHEN 'basic' THEN CASE WHEN fs.Bas THEN 'The allowance of the free room licence is set.' ELSE 'The allowance of the free room licence is not set (verify the allowance against Microsoft''s current terms).' END
            ELSE '' END AS StateReason
FROM Room_Rule r LEFT JOIN n ON n.Rule = r.Rule CROSS JOIN fs;

-- One row per distinct text found in the booking lists (approvers = ResourceDelegates, and the BookInPolicy, RequestInPolicy and RequestOutOfPolicy
-- lists), resolved once. The text has no fixed form (a name, an address, DOMAIN\name, a distinguished name, a canonical path, an SID), so it is
-- resolved in a fixed order and the first step that finds exactly one object wins (docs\field-guide\patterns.md, section 1):
--   Cls      an SID (S-1-...) is an account that no longer exists ('orphan'); anything else is a name.
--   Lk       the text to look up: the part after the backslash of DOMAIN\name, the first CN= of a distinguished name, the part after the last slash
--            of a canonical path, else the text.
--   steps    1 an object id (Entra_User.Id, Exo_Mailbox.ExternalDirectoryObjectId); 2 an address containing @ (user principal name, mail, mailbox
--            address); 3 an account name (on-premises account name, mailbox alias); 4 a display name or name (mailboxes only).
--   One object at the winning step: resolved. More than one: Kind 'Ambiguous', never the first. None: 'Not matched'.
--   Kind: Deleted account, User, Guest user, Mailbox (a shared, room or equipment mailbox), Ambiguous, Not matched.
--   VERIFY ON TENANT: the form in which Get-CalendarProcessing returns the entries of ResourceDelegates and of the policy lists (this feed stores
--   them as the text of each entry).
DROP VIEW IF EXISTS Room_Name;
CREATE VIEW Room_Name AS
WITH raw AS MATERIALIZED (
         SELECT lower(trim(j.value)) AS k, trim(j.value) AS Raw FROM Exo_CalendarProcessing_Current c, json_each(CASE WHEN json_valid(c.ResourceDelegates) THEN c.ResourceDelegates ELSE '[]' END) j WHERE j.type = 'text'
         UNION ALL SELECT lower(trim(j.value)), trim(j.value) FROM Exo_CalendarProcessing_Current c, json_each(CASE WHEN json_valid(c.BookInPolicy) THEN c.BookInPolicy ELSE '[]' END) j WHERE j.type = 'text'
         UNION ALL SELECT lower(trim(j.value)), trim(j.value) FROM Exo_CalendarProcessing_Current c, json_each(CASE WHEN json_valid(c.RequestInPolicy) THEN c.RequestInPolicy ELSE '[]' END) j WHERE j.type = 'text'
         UNION ALL SELECT lower(trim(j.value)), trim(j.value) FROM Exo_CalendarProcessing_Current c, json_each(CASE WHEN json_valid(c.RequestOutOfPolicy) THEN c.RequestOutOfPolicy ELSE '[]' END) j WHERE j.type = 'text'),
     s AS MATERIALIZED (SELECT k, MIN(Raw) AS Raw FROM raw WHERE k <> '' GROUP BY k),
     c AS MATERIALIZED (
         SELECT k, Raw,
                CASE WHEN k GLOB 's-1-[0-9]*' THEN 'orphan' ELSE 'name' END AS Cls,
                CASE WHEN k LIKE '%\%' THEN substr(k, instr(k, '\') + 1)
                     WHEN k LIKE 'cn=%' THEN CASE WHEN instr(k, ',') > 0 THEN substr(k, 4, instr(k, ',') - 4) ELSE substr(k, 4) END
                     WHEN k LIKE '%/%' THEN substr(k, length(rtrim(k, replace(k, '/', ''))) + 1)
                     ELSE k END AS Lk
         FROM s),
     n AS MATERIALIZED (SELECT DISTINCT Lk FROM c WHERE Cls = 'name' AND Lk <> ''),
     na AS MATERIALIZED (SELECT Lk FROM n WHERE Lk LIKE '%@%'),
     nb AS MATERIALIZED (SELECT Lk FROM n WHERE Lk NOT LIKE '%@%'),
     uu AS MATERIALIZED (
         SELECT lower(u.Id) AS Id, lower(u.UserPrincipalName) AS Upn, lower(u.Mail) AS Mail, lower(u.OnPremisesSamAccountName) AS Sam
         FROM na JOIN Entra_User_Current u ON u.UserPrincipalName = na.Lk COLLATE NOCASE
         UNION ALL
         SELECT lower(u.Id), lower(u.UserPrincipalName), lower(u.Mail), lower(u.OnPremisesSamAccountName)
         FROM nb JOIN Entra_User_Current u ON u.Id = nb.Lk COLLATE NOCASE
         UNION ALL
         SELECT lower(Id), lower(UserPrincipalName), lower(Mail), lower(OnPremisesSamAccountName) FROM Entra_User_Current
         WHERE lower(Mail) IN (SELECT Lk FROM na) OR lower(OnPremisesSamAccountName) IN (SELECT Lk FROM nb)),
     mm AS MATERIALIZED (
         SELECT lower(ExternalDirectoryObjectId) AS Id, lower(UserPrincipalName) AS Upn, lower(PrimarySmtpAddress) AS Smtp, lower(Alias) AS Alias, lower(Name) AS Nm, lower(DisplayName) AS Dn
         FROM Exo_Mailbox_Current
         WHERE lower(UserPrincipalName) IN (SELECT Lk FROM n) OR lower(ExternalDirectoryObjectId) IN (SELECT Lk FROM n) OR lower(PrimarySmtpAddress) IN (SELECT Lk FROM n)
            OR lower(Alias) IN (SELECT Lk FROM n) OR lower(Name) IN (SELECT Lk FROM n) OR lower(DisplayName) IN (SELECT Lk FROM n)),
     uk AS MATERIALIZED (SELECT * FROM (
         SELECT Id AS K, 1 AS Step, 'Object id' AS Via, Upn AS Obj FROM uu
         UNION ALL SELECT Upn, 2, 'Address', Upn FROM uu UNION ALL SELECT Mail, 2, 'Address', Upn FROM uu
         UNION ALL SELECT Sam, 3, 'Account name', Upn FROM uu
         UNION ALL SELECT Id, 1, 'Object id', Upn FROM mm
         UNION ALL SELECT Upn, 2, 'Address', Upn FROM mm UNION ALL SELECT Smtp, 2, 'Address', Upn FROM mm
         UNION ALL SELECT Alias, 3, 'Account name', Upn FROM mm
         UNION ALL SELECT Dn, 4, 'Display name', Upn FROM mm UNION ALL SELECT Nm, 4, 'Display name', Upn FROM mm) WHERE K IN (SELECT Lk FROM n)),
     cand AS MATERIALIZED (
         SELECT c.k, uk.Step, uk.Via, uk.Obj FROM c JOIN uk ON uk.K = c.Lk
         WHERE c.Cls = 'name' AND uk.K <> '' AND uk.Obj IS NOT NULL AND (uk.Step = 1 OR (c.Lk LIKE '%@%') = (uk.Step = 2))),
     best AS MATERIALIZED (SELECT k, MIN(Step) AS Step FROM cand GROUP BY k),
     pick AS MATERIALIZED (
         SELECT x.k, COUNT(DISTINCT x.Obj) AS Objs, MIN(x.Obj) AS Obj, MIN(x.Via) AS Via
         FROM cand x JOIN best ON best.k = x.k AND best.Step = x.Step GROUP BY x.k)
SELECT
    c.k, c.Raw, c.Cls,
    CASE c.Cls WHEN 'orphan' THEN 'Deleted account'
         ELSE CASE WHEN p.k IS NULL THEN 'Not matched' WHEN p.Objs > 1 THEN 'Ambiguous'
                   WHEN mb.RecipientTypeDetails IS NOT NULL AND mb.RecipientTypeDetails <> 'UserMailbox' THEN 'Mailbox'
                   WHEN lower(COALESCE(eu.UserType, '')) = 'guest' OR p.Obj LIKE '%#ext#%' THEN 'Guest user'
                   ELSE 'User' END END AS Kind,
    CASE WHEN p.Objs = 1 THEN p.Via END AS ResolvedVia,
    CASE WHEN p.Objs = 1 THEN p.Obj END AS ObjKey,
    CASE WHEN p.Objs = 1 THEN COALESCE(eu.DisplayName, mb.DisplayName) END AS ObjName,
    CASE WHEN p.Objs = 1 THEN eu.UserType END AS UserType,
    CASE WHEN p.Objs = 1 THEN eu.AccountEnabled END AS AccountEnabled
FROM c LEFT JOIN pick p ON p.k = c.k
LEFT JOIN Entra_User_Current eu ON p.Objs = 1 AND eu.UserPrincipalName = p.Obj COLLATE NOCASE
LEFT JOIN Exo_Mailbox_Current mb ON p.Objs = 1 AND mb.UserPrincipalName = p.Obj COLLATE NOCASE;

-- One row per room or equipment mailbox (Exo_Mailbox, RoomMailbox and EquipmentMailbox), with its location, capacity and the quality of both.
--   Kind                Room or Equipment.
--   Capacity            the capacity of the Places entry (Place_Room), else the mailbox's ResourceCapacity; a value of 0 or less is no value. CapacitySource says which.
--   Building, Floor     from the Places entry only (the mailbox has no such field). Floor is the floor label, else the floor number as text. A floor number of 0 is a
--                       value (the ground floor). VERIFY ON TENANT: that an unset floor number comes back empty, not as 0.
--   City, Country       the Places entry (its address), else the city and country of the room's directory account; CitySource and CountrySource say which.
--   Office, Department  the Office text of the mailbox and the department of the account, as they are.
--   HasPlace            1 when the Places directory has an entry with the same address as the mailbox (matched on the lower-cased address).
--   PlacesLoaded        1 when the Places feed has landed at least one room; ListsLoaded 1 when it has landed at least one room list.
--   ListCount           in how many room lists the room is a member.
--   VideoDevice, AudioDevice, DisplayDevice   the device names written in the Places entry (text a person typed, not a device inventory).
--   Missing flags       0/1, rooms only, and each one only where the data can tell: MissingCapacity, MissingBuilding and MissingFloor (the room has a
--                       Places entry and the field is empty), MissingCity, MissingCountry, NoPlaceRecord (a room with no Places entry, only when the Places
--                       feed has landed), NotInRoomList (only when the Places feed has landed at least one room list).
--   FieldsFilled, PercentComplete   of the five fields capacity, building, floor, city, country: how many have a value, and the percentage; empty when the
--                       Places feed has not landed (the building and the floor cannot be known) and for equipment.
DROP VIEW IF EXISTS Room_Inventory;
CREATE VIEW Room_Inventory AS
WITH st AS MATERIALIZED (SELECT EXISTS (SELECT 1 FROM Place_Room_Current) AS PlacesLoaded, EXISTS (SELECT 1 FROM Place_RoomList_Current) AS ListsLoaded,
                              ss.CapacitySmallMax, ss.CapacityMediumMax, ss.NamePattern, dd.MailboxDate,
                              (EXISTS (SELECT 1 FROM Setup_EntityMap) OR EXISTS (SELECT 1 FROM Setup_EntityException)) AS MapLoaded
                       FROM Room_Setting ss CROSS JOIN Room_DataDate dd),
     en AS MATERIALIZED (SELECT lower(ObjectKey) AS K, MIN(Entity) AS Entity, MIN(EntityGroup) AS EntityGroup, MIN(Confidence) AS Confidence FROM Mgg_ObjectEntity WHERE ObjectType = 'User' GROUP BY lower(ObjectKey)),
     pl AS MATERIALIZED (
         SELECT lower(trim(EmailAddress)) AS K,
                MAX(CASE WHEN CAST(Capacity AS INTEGER) > 0 THEN CAST(Capacity AS INTEGER) END) AS PCapacity,
                MIN(NULLIF(trim(Building), '')) AS PBuilding, MAX(CAST(FloorNumber AS INTEGER)) AS PFloorNumber, MIN(NULLIF(trim(FloorLabel), '')) AS PFloorLabel,
                MIN(NULLIF(trim(City), '')) AS PCity, MIN(NULLIF(trim(State), '')) AS PState, MIN(NULLIF(trim(CountryOrRegion), '')) AS PCountry,
                MIN(NULLIF(trim(Street), '')) AS PStreet, MIN(NULLIF(trim(PostalCode), '')) AS PPostal, MIN(NULLIF(trim(BookingType), '')) AS PBookingType,
                MIN(NULLIF(trim(AudioDeviceName), '')) AS PAudio, MIN(NULLIF(trim(VideoDeviceName), '')) AS PVideo, MIN(NULLIF(trim(DisplayDeviceName), '')) AS PDisplay
         FROM Place_Room_Current WHERE EmailAddress IS NOT NULL AND trim(EmailAddress) <> '' GROUP BY lower(trim(EmailAddress))),
     lc AS MATERIALIZED (
         SELECT lower(trim(RoomEmail)) AS K, COUNT(DISTINCT lower(trim(RoomListEmail))) AS Lists
         FROM Place_RoomListMember_Current WHERE RoomEmail IS NOT NULL AND trim(RoomEmail) <> '' GROUP BY lower(trim(RoomEmail))),
     b AS (
         SELECT m.ExternalDirectoryObjectId, m.UserPrincipalName, m.PrimarySmtpAddress, m.DisplayName, m.RecipientTypeDetails, m.WhenCreated, m.AccountDisabled, m.HiddenFromAddressListsEnabled,
                COALESCE(u1.AccountEnabled, u2.AccountEnabled) AS DirEnabled, COALESCE(u1.Id, u2.Id) AS DirId,
                NULLIF(trim(m.Office), '') AS Office,
                CASE WHEN CAST(m.ResourceCapacity AS INTEGER) > 0 THEN CAST(m.ResourceCapacity AS INTEGER) END AS MbxCapacity,
                COALESCE(u1.Department, u2.Department) AS Department,
                NULLIF(trim(COALESCE(u1.City, u2.City)), '') AS AcctCity, NULLIF(trim(COALESCE(u1.Country, u2.Country)), '') AS AcctCountry,
                pl.K AS PlaceK, pl.PCapacity, pl.PBuilding, pl.PFloorNumber, pl.PFloorLabel, pl.PCity, pl.PState, pl.PCountry, pl.PStreet, pl.PPostal, pl.PBookingType,
                pl.PAudio, pl.PVideo, pl.PDisplay, COALESCE(lc.Lists, 0) AS Lists
         FROM Exo_Mailbox_Current m
         LEFT JOIN Entra_User_Current u1 ON u1.Id = m.ExternalDirectoryObjectId COLLATE NOCASE
         LEFT JOIN Entra_User_Current u2 ON u1.Id IS NULL AND u2.UserPrincipalName = m.UserPrincipalName COLLATE NOCASE
         LEFT JOIN pl ON pl.K = lower(trim(m.PrimarySmtpAddress))
         LEFT JOIN lc ON lc.K = lower(trim(m.PrimarySmtpAddress))
         WHERE m.RecipientTypeDetails IN ('RoomMailbox', 'EquipmentMailbox') AND m.UserPrincipalName IS NOT NULL AND trim(m.UserPrincipalName) <> ''),
     c AS (
         SELECT b.*, st.PlacesLoaded, st.ListsLoaded, st.MapLoaded, st.MailboxDate, st.CapacitySmallMax, st.CapacityMediumMax, st.NamePattern,
                CASE b.RecipientTypeDetails WHEN 'RoomMailbox' THEN 'Room' ELSE 'Equipment' END AS Kind,
                COALESCE(b.PCapacity, b.MbxCapacity) AS Capacity,
                CASE WHEN b.PCapacity IS NOT NULL THEN 'Places' WHEN b.MbxCapacity IS NOT NULL THEN 'Mailbox' END AS CapacitySource,
                COALESCE(b.PFloorLabel, CAST(b.PFloorNumber AS TEXT)) AS Floor,
                COALESCE(b.PCity, b.AcctCity) AS City, CASE WHEN b.PCity IS NOT NULL THEN 'Places' WHEN b.AcctCity IS NOT NULL THEN 'Account' END AS CitySource,
                COALESCE(b.PCountry, b.AcctCountry) AS Country, CASE WHEN b.PCountry IS NOT NULL THEN 'Places' WHEN b.AcctCountry IS NOT NULL THEN 'Account' END AS CountrySource,
                CASE WHEN b.PlaceK IS NULL THEN 0 ELSE 1 END AS HasPlace
         FROM b CROSS JOIN st),
     e AS (
         SELECT c.*, en.Entity AS EEntity, en.EntityGroup AS EGroup, en.Confidence AS EConf,
                CASE WHEN c.MapLoaded = 0 THEN 'No entity map loaded' ELSE COALESCE(en.Confidence, '7 Unknown') END AS EWords
         FROM c LEFT JOIN en ON en.K = lower(c.ExternalDirectoryObjectId))
SELECT
    lower(c.UserPrincipalName) AS RoomKey, c.UserPrincipalName, c.PrimarySmtpAddress, c.DisplayName, lower(c.ExternalDirectoryObjectId) AS ObjectId,
    c.RecipientTypeDetails, c.Kind,
    CASE WHEN lower(CAST(c.AccountDisabled AS TEXT)) IN ('1', 'true') THEN 1 ELSE 0 END AS AccountDisabled,
    c.WhenCreated AS Created,
    CASE WHEN c.WhenCreated GLOB '[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]*' AND c.MailboxDate IS NOT NULL THEN CAST(julianday(c.MailboxDate) - julianday(substr(c.WhenCreated, 1, 10)) AS INTEGER) END AS AgeDays,
    c.Office, c.Department, c.Capacity, c.CapacitySource,
    c.PBuilding AS Building, c.Floor, c.PFloorNumber AS FloorNumber, c.PFloorLabel AS FloorLabel,
    c.City, c.CitySource, c.PState AS State, c.Country, c.CountrySource, c.PStreet AS Street, c.PPostal AS PostalCode,
    c.PBookingType AS PlaceBookingType, c.PVideo AS VideoDevice, c.PAudio AS AudioDevice, c.PDisplay AS DisplayDevice,
    c.HasPlace, c.PlacesLoaded, c.ListsLoaded, c.Lists AS ListCount,
    CASE WHEN lower(CAST(c.HiddenFromAddressListsEnabled AS TEXT)) IN ('1', 'true') THEN 1 WHEN c.HiddenFromAddressListsEnabled IS NULL THEN NULL ELSE 0 END AS Hidden,
    CASE WHEN lower(CAST(c.DirEnabled AS TEXT)) IN ('1', 'true') THEN 1 WHEN c.DirEnabled IS NULL THEN NULL ELSE 0 END AS DirectoryEnabled, lower(c.DirId) AS DirectoryId,
    CASE WHEN c.Capacity IS NULL THEN 'No capacity' WHEN c.Capacity <= c.CapacitySmallMax THEN 'Small' WHEN c.Capacity <= c.CapacityMediumMax THEN 'Medium' ELSE 'Large' END AS CapacityBand,
    COALESCE(c.PBuilding, c.City) AS Site, CASE WHEN c.PBuilding IS NOT NULL THEN 'Building' WHEN c.City IS NOT NULL THEN 'City' END AS SiteSource,
    CASE WHEN c.Kind = 'Room' AND c.NamePattern IS NOT NULL AND c.DisplayName IS NOT NULL AND lower(c.DisplayName) NOT GLOB lower(c.NamePattern) THEN 1 ELSE 0 END AS NameOffPattern,
    c.EEntity AS Entity, c.EGroup AS EntityGroup, c.EConf AS EntityConfidence,
    COALESCE(c.EEntity, c.EWords) AS EntityLabel,
    COALESCE(c.EGroup, CASE WHEN c.EEntity IS NOT NULL THEN '(no group)' ELSE c.EWords END) AS EntityGroupLabel,
    CASE WHEN c.Kind = 'Room' AND c.Capacity IS NULL THEN 1 ELSE 0 END AS MissingCapacity,
    CASE WHEN c.Kind = 'Room' AND c.HasPlace = 1 AND c.PBuilding IS NULL THEN 1 ELSE 0 END AS MissingBuilding,
    CASE WHEN c.Kind = 'Room' AND c.HasPlace = 1 AND c.Floor IS NULL THEN 1 ELSE 0 END AS MissingFloor,
    CASE WHEN c.Kind = 'Room' AND c.City IS NULL THEN 1 ELSE 0 END AS MissingCity,
    CASE WHEN c.Kind = 'Room' AND c.Country IS NULL THEN 1 ELSE 0 END AS MissingCountry,
    CASE WHEN c.Kind = 'Room' AND c.PlacesLoaded = 1 AND c.HasPlace = 0 THEN 1 ELSE 0 END AS NoPlaceRecord,
    CASE WHEN c.Kind = 'Room' AND c.ListsLoaded = 1 AND c.Lists = 0 THEN 1 ELSE 0 END AS NotInRoomList,
    CASE WHEN c.Kind = 'Room' AND c.PlacesLoaded = 1
         THEN (c.Capacity IS NOT NULL) + (c.PBuilding IS NOT NULL) + (c.Floor IS NOT NULL) + (c.City IS NOT NULL) + (c.Country IS NOT NULL) END AS FieldsFilled,
    CASE WHEN c.Kind = 'Room' AND c.PlacesLoaded = 1
         THEN ROUND(20.0 * ((c.Capacity IS NOT NULL) + (c.PBuilding IS NOT NULL) + (c.Floor IS NOT NULL) + (c.City IS NOT NULL) + (c.Country IS NOT NULL)), 0) END AS PercentComplete
FROM e AS c;

-- One row per entry of the booking lists of a room or equipment mailbox, resolved (Room_Name).
--   Role   Approver (ResourceDelegates: the people who approve requests), May book (BookInPolicy: book without approval), Must request (RequestInPolicy:
--          their requests go to the approvers), May request out of policy (RequestOutOfPolicy).
--   Entry  the text as Exchange returned it. Kind, ApproverKey (the lower-cased user principal name), ApproverName and AccountEnabled as in Room_Name.
--   Problem 'Deleted account' (an SID), 'Not found' (no user or mailbox has this name: a removed account, or a group, which is not expanded here),
--           'Ambiguous name', 'Disabled account' (the directory account is disabled), else 'OK'.
DROP VIEW IF EXISTS Room_Approver;
CREATE VIEW Room_Approver AS
WITH x AS MATERIALIZED (
         SELECT lower(trim(c.Mailbox)) AS RoomKey, 'Approver' AS Role, 1 AS Sort, lower(trim(j.value)) AS k, trim(j.value) AS Entry FROM Exo_CalendarProcessing_Current c, json_each(CASE WHEN json_valid(c.ResourceDelegates) THEN c.ResourceDelegates ELSE '[]' END) j WHERE j.type = 'text' AND trim(j.value) <> ''
         UNION ALL SELECT lower(trim(c.Mailbox)), 'May book', 2, lower(trim(j.value)), trim(j.value) FROM Exo_CalendarProcessing_Current c, json_each(CASE WHEN json_valid(c.BookInPolicy) THEN c.BookInPolicy ELSE '[]' END) j WHERE j.type = 'text' AND trim(j.value) <> ''
         UNION ALL SELECT lower(trim(c.Mailbox)), 'Must request', 3, lower(trim(j.value)), trim(j.value) FROM Exo_CalendarProcessing_Current c, json_each(CASE WHEN json_valid(c.RequestInPolicy) THEN c.RequestInPolicy ELSE '[]' END) j WHERE j.type = 'text' AND trim(j.value) <> ''
         UNION ALL SELECT lower(trim(c.Mailbox)), 'May request out of policy', 4, lower(trim(j.value)), trim(j.value) FROM Exo_CalendarProcessing_Current c, json_each(CASE WHEN json_valid(c.RequestOutOfPolicy) THEN c.RequestOutOfPolicy ELSE '[]' END) j WHERE j.type = 'text' AND trim(j.value) <> ''),
     n AS MATERIALIZED (SELECT k, Kind, ObjKey, ObjName, AccountEnabled FROM Room_Name)
SELECT x.RoomKey, x.Role, x.Entry, COALESCE(n.Kind, 'Not matched') AS Kind, n.ObjKey AS ApproverKey, COALESCE(n.ObjName, x.Entry) AS ApproverName, n.AccountEnabled,
       CASE WHEN n.Kind = 'Deleted account' THEN 'Deleted account'
            WHEN n.Kind IS NULL OR n.Kind = 'Not matched' THEN 'Not found'
            WHEN n.Kind = 'Ambiguous' THEN 'Ambiguous name'
            WHEN lower(CAST(n.AccountEnabled AS TEXT)) IN ('0', 'false') THEN 'Disabled account'
            ELSE 'OK' END AS Problem,
       x.Sort AS RoleSort,
       CASE WHEN n.Kind = 'Deleted account' THEN 'Deleted account' ELSE COALESCE(n.ObjName, x.Entry) END AS ApproverNameShown
FROM x LEFT JOIN n ON n.k = x.k;

-- Who has Full Access to a room or equipment mailbox: one row per entry of the mailbox permission feed that is not inherited, not a Deny entry and
-- not the mailbox's own account or a system account. Full Access on a room mailbox is a misconfiguration (ACC-FULL): the designed way is calendar delegates (Room_CalendarAccess).
--   Trustee      the holder as written by Exchange (a name, DOMAIN\name, an address or an SID).
--   HolderKind   User, Guest user, Mailbox (another mailbox), Deleted account (an SID), Not matched (a group, or an account that no longer exists: groups are not expanded here).
--                An address or an on-premises account name is matched to the user list; a display name only to mailboxes.
DROP VIEW IF EXISTS Room_FullAccess;
CREATE VIEW Room_FullAccess AS
WITH uk AS MATERIALIZED (
         SELECT lower(UserPrincipalName) AS k, UserType FROM Entra_User_Current WHERE UserPrincipalName IS NOT NULL
         UNION ALL SELECT lower(Mail), UserType FROM Entra_User_Current WHERE Mail IS NOT NULL AND trim(Mail) <> ''
         UNION ALL SELECT lower(OnPremisesSamAccountName), UserType FROM Entra_User_Current WHERE OnPremisesSamAccountName IS NOT NULL AND trim(OnPremisesSamAccountName) <> ''),
     mk AS MATERIALIZED (
         SELECT lower(UserPrincipalName) AS k FROM Exo_Mailbox_Current WHERE UserPrincipalName IS NOT NULL
         UNION ALL SELECT lower(PrimarySmtpAddress) FROM Exo_Mailbox_Current WHERE PrimarySmtpAddress IS NOT NULL
         UNION ALL SELECT lower(Alias) FROM Exo_Mailbox_Current WHERE Alias IS NOT NULL
         UNION ALL SELECT lower(DisplayName) FROM Exo_Mailbox_Current WHERE DisplayName IS NOT NULL),
     p AS (
         SELECT lower(trim(p.Mailbox)) AS RoomKey, trim(p."User") AS Trustee, p.AccessRights AS Rights,
                CASE WHEN lower(trim(p."User")) LIKE '%\%' THEN substr(lower(trim(p."User")), instr(lower(trim(p."User")), '\') + 1) ELSE lower(trim(p."User")) END AS T
         FROM Exo_MailboxPermission_Current p
         WHERE p.Mailbox IS NOT NULL AND p."User" IS NOT NULL AND trim(p."User") <> '' AND instr(COALESCE(p.AccessRights, ''), 'FullAccess') > 0
           AND lower(CAST(p.IsInherited AS TEXT)) NOT IN ('1', 'true') AND lower(CAST(p.Deny AS TEXT)) NOT IN ('1', 'true')
           AND lower(trim(p."User")) NOT LIKE 'nt authority\%' AND lower(trim(p."User")) NOT LIKE 'nt service\%' AND lower(trim(p."User")) NOT LIKE 'builtin\%' AND lower(trim(p."User")) <> 'self'
           AND lower(trim(p.Mailbox)) IN (SELECT lower(UserPrincipalName) FROM Exo_Mailbox_Current WHERE RecipientTypeDetails IN ('RoomMailbox', 'EquipmentMailbox')))
SELECT p.RoomKey, p.Trustee, p.Rights,
       CASE WHEN p.T GLOB 's-1-[0-9]*' THEN 'Deleted account'
            WHEN p.T IN (SELECT k FROM uk) THEN CASE WHEN lower(COALESCE((SELECT MIN(UserType) FROM uk WHERE uk.k = p.T), '')) = 'guest' THEN 'Guest user' ELSE 'User' END
            WHEN p.T IN (SELECT k FROM mk) THEN 'Mailbox' ELSE 'Not matched' END AS HolderKind,
       CASE WHEN p.T GLOB 's-1-[0-9]*' THEN 'Deleted account' ELSE p.Trustee END AS TrusteeNameShown, CASE WHEN p.Rights IS NULL THEN NULL ELSE trim(replace(replace(replace(replace(replace(replace(p.Rights, '[', ''), ']', ''), '"', ''), ', ', ','), ',', ', '), '  ', ' ')) END AS RightsWords
FROM p;

-- The calendar folder permissions of room and equipment mailboxes (feed exo-mailbox-folder-permissions, the Calendar folder only): one row per mailbox.
-- That feed is a visit over every mailbox and reads every folder unless the setting folderTypes is ["Calendar"]; this view reads only the Calendar folder of room and equipment mailboxes.
--   FolderRead     1 when the feed has read the mailbox (state Active); every column below says Not read yet until then.
--   Level words    Owner, Edit (Editor, Author, edit or delete rights), Read (Reviewer, read rights), Create only (Contributor), Limited details (free/busy with subject and place),
--                  Free/busy, None. Roles and single rights are both recognised by name; the first name that fits wins in that order (as in the mailboxes report).
--                  VERIFY ON TENANT: the names Get-EXOMailboxFolderPermission returns for a role and for single rights, and for the Default and Anonymous entries.
--   DefaultLevel, DefaultRank   the level of the Default entry (everyone in the organisation); AnonymousLevel the level of the Anonymous entry.
--   SubjectReadable  1 when the Default level shows the subject (Limited details or more), 0 when it does not, empty when not read yet.
--   DelegateCount  explicit entries (not Default, not Anonymous) that can edit the calendar (Edit or Owner, or flagged as a delegate): the designed way to manage a room.
--   ExplicitCount  all explicit entries that grant something.
DROP VIEW IF EXISTS Room_CalendarAccess;
CREATE VIEW Room_CalendarAccess AS
WITH f AS MATERIALIZED (
         SELECT lower(trim(Mailbox)) AS RoomKey, lower(COALESCE("User", '')) AS U, lower(COALESCE(UserType, '')) AS UT, lower(COALESCE(AccessRights, '')) AS A
         FROM Exo_FolderPermission_Current WHERE Mailbox IS NOT NULL AND lower(COALESCE(FolderType, '')) = 'calendar'),
     r AS MATERIALIZED (
         SELECT RoomKey, CASE WHEN U = 'default' OR UT = 'default' THEN 'D' WHEN U = 'anonymous' OR UT = 'anonymous' THEN 'A' ELSE 'X' END AS Who,
                CASE WHEN instr(A, 'owner') > 0 THEN 6
                     WHEN instr(A, 'editor') > 0 OR instr(A, 'author') > 0 OR instr(A, 'editallitems') > 0 OR instr(A, 'deleteallitems') > 0 OR instr(A, 'editowneditems') > 0 THEN 5
                     WHEN instr(A, 'reviewer') > 0 OR instr(A, 'readitems') > 0 THEN 4
                     WHEN instr(A, 'contributor') > 0 OR instr(A, 'createitems') > 0 THEN 3
                     WHEN instr(A, 'limiteddetails') > 0 THEN 2
                     WHEN instr(A, 'availabilityonly') > 0 THEN 1
                     ELSE 0 END AS Rank
         FROM f),
     g AS MATERIALIZED (
         SELECT RoomKey, MAX(CASE WHEN Who = 'D' THEN Rank END) AS DRank, MAX(CASE WHEN Who = 'A' THEN Rank END) AS ARank,
                SUM(CASE WHEN Who = 'X' AND Rank >= 5 THEN 1 ELSE 0 END) AS Delegates, SUM(CASE WHEN Who = 'X' AND Rank >= 1 THEN 1 ELSE 0 END) AS Explicit
         FROM r GROUP BY RoomKey),
     v AS MATERIALIZED (SELECT lower(trim(Mailbox)) AS RoomKey, MIN(State) AS State FROM Exo_FolderPermissionVisit_Current WHERE Mailbox IS NOT NULL GROUP BY lower(trim(Mailbox)))
SELECT lower(m.UserPrincipalName) AS RoomKey,
       CASE WHEN v.State = 'Active' THEN 1 ELSE 0 END AS FolderRead, COALESCE(v.State, 'Not read yet') AS FolderState,
       CASE WHEN v.State <> 'Active' OR v.State IS NULL THEN 'Not read yet' WHEN g.DRank IS NULL THEN 'None' ELSE
            CASE g.DRank WHEN 6 THEN 'Owner' WHEN 5 THEN 'Edit' WHEN 4 THEN 'Read' WHEN 3 THEN 'Create only' WHEN 2 THEN 'Limited details' WHEN 1 THEN 'Free/busy' ELSE 'None' END END AS DefaultLevel,
       CASE WHEN v.State = 'Active' THEN COALESCE(g.DRank, 0) END AS DefaultRank,
       CASE WHEN v.State <> 'Active' OR v.State IS NULL THEN 'Not read yet' WHEN g.ARank IS NULL THEN 'None' ELSE
            CASE g.ARank WHEN 6 THEN 'Owner' WHEN 5 THEN 'Edit' WHEN 4 THEN 'Read' WHEN 3 THEN 'Create only' WHEN 2 THEN 'Limited details' WHEN 1 THEN 'Free/busy' ELSE 'None' END END AS AnonymousLevel,
       CASE WHEN v.State = 'Active' THEN CASE WHEN COALESCE(g.DRank, 0) >= 2 THEN 1 ELSE 0 END END AS SubjectReadable,
       CASE WHEN v.State = 'Active' THEN COALESCE(g.Delegates, 0) END AS DelegateCount, CASE WHEN v.State = 'Active' THEN COALESCE(g.Explicit, 0) END AS ExplicitCount
FROM Exo_Mailbox_Current m LEFT JOIN v ON v.RoomKey = lower(m.UserPrincipalName) LEFT JOIN g ON g.RoomKey = lower(m.UserPrincipalName)
WHERE m.RecipientTypeDetails IN ('RoomMailbox', 'EquipmentMailbox') AND m.UserPrincipalName IS NOT NULL AND trim(m.UserPrincipalName) <> '';

-- Who may send as a room or equipment mailbox (Exo_RecipientPermission, feed exo-recipient-permissions, the whole tenant): one row per Send As entry that is not inherited,
-- not a Deny entry and not the mailbox itself or a system account. Identity is matched to a room by address, alias, name or display name; a text that fits more than one mailbox is left out.
DROP VIEW IF EXISTS Room_SendAs;
CREATE VIEW Room_SendAs AS
WITH rm AS MATERIALIZED (SELECT lower(UserPrincipalName) AS RoomKey, lower(PrimarySmtpAddress) AS Smtp, lower(Alias) AS Alias, lower(Name) AS Nm, lower(DisplayName) AS Dn
                         FROM Exo_Mailbox_Current WHERE RecipientTypeDetails IN ('RoomMailbox', 'EquipmentMailbox') AND UserPrincipalName IS NOT NULL),
     rk AS MATERIALIZED (SELECT k, MIN(RoomKey) AS RoomKey FROM (
                             SELECT RoomKey AS k, RoomKey FROM rm UNION ALL SELECT Smtp, RoomKey FROM rm WHERE Smtp IS NOT NULL UNION ALL SELECT Alias, RoomKey FROM rm WHERE Alias IS NOT NULL
                             UNION ALL SELECT Nm, RoomKey FROM rm WHERE Nm IS NOT NULL UNION ALL SELECT Dn, RoomKey FROM rm WHERE Dn IS NOT NULL) GROUP BY k HAVING COUNT(DISTINCT RoomKey) = 1)
SELECT rk.RoomKey, trim(p.Trustee) AS Trustee, p.AccessRights AS Rights,
       CASE WHEN lower(trim(p.Trustee)) GLOB 's-1-[0-9]*' THEN 'Deleted account' ELSE trim(p.Trustee) END AS TrusteeNameShown, CASE WHEN p.AccessRights IS NULL THEN NULL ELSE trim(replace(replace(replace(replace(replace(replace(p.AccessRights, '[', ''), ']', ''), '"', ''), ', ', ','), ',', ', '), '  ', ' ')) END AS RightsWords
FROM Exo_RecipientPermission_Current p JOIN rk ON rk.k = lower(trim(p."Identity"))
WHERE p.Trustee IS NOT NULL AND trim(p.Trustee) <> '' AND (p.AccessRights IS NULL OR instr(lower(p.AccessRights), 'sendas') > 0)
  AND lower(COALESCE(p.AccessControlType, '')) <> 'deny' AND lower(CAST(p.IsInherited AS TEXT)) NOT IN ('1', 'true')
  AND lower(trim(p.Trustee)) NOT LIKE 'nt authority\%' AND lower(trim(p.Trustee)) NOT LIKE 'nt service\%' AND lower(trim(p.Trustee)) NOT LIKE 'builtin\%' AND lower(trim(p.Trustee)) <> 'self'
  AND lower(trim(p.Trustee)) <> lower(trim(p."Identity"));

-- One row per room or equipment mailbox with its booking rules (Get-CalendarProcessing, feed exo-calendar-processing). Every collected field is carried.
--   BookingRead     1 when the feed has read the mailbox; every column below is empty or 'Not read yet' until then. BookingState is the state of the visit (Active, NotFound, or 'Not read yet').
--   FullAccessRead  1 when the Full Access feed has read the mailbox (FullAccessEntries is then complete; else it is 0 because nothing was read).
--   AutomateProcessing  as Exchange says: AutoAccept (the mailbox answers requests itself), AutoUpdate or None (it does not).
--   AllBook, AllRequestIn, AllRequestOut   0/1: everyone may book without approval; everyone's requests go to the approvers; everyone's out-of-policy requests go to them.
--   BookInCount, RequestInCount, RequestOutCount, ApproverCount   the length of the lists BookInPolicy, RequestInPolicy, RequestOutOfPolicy and ResourceDelegates.
--   RequestPath     1 when some request goes to the approvers (AllRequestIn, a RequestInPolicy list, AllRequestOut or a RequestOutOfPolicy list).
--   BookingMode     Not read yet; No automatic processing (not AutoAccept); Auto-accept, everyone (AllBook); Auto-accept for listed people (a BookInPolicy
--                   list, no request path); Listed people book, others ask (a list and a request path); Approval required (no list, a request path);
--                   Nobody can book (no AllBook, no list, no request path).
--                   VERIFY ON TENANT: that a request path with AllBook 0 means the delegates are asked, and that an empty ResourceDelegates list leaves the request without an answer.
--   WhoMayBook      Everyone, Listed people, Approvers decide, Nobody, Not applicable (mode No automatic processing), Not read yet.
--   DisabledApprovers, GoneApprovers, WorkingApprovers   approvers whose account is disabled; whose name is deleted or not found; the others (a name that is ambiguous counts as working).
--   FullAccessEntries   entries in Room_FullAccess for this mailbox (people other than the approvers who can open it). DelegateCount, SendAsEntries: calendar delegates (Room_CalendarAccess) and Send As entries (Room_SendAs).
--   AccessState     Full access held (a misconfiguration), Delegates only (the designed way), Neither, Not read yet (the Full Access feed or the calendar folder feed has not read the mailbox, so it cannot be told).
--   WindowDays, MaxDurationMinutes, AllowConflicts, AllowRecurring, WorkHoursOnly   the limits as set. EnforceSchedulingHorizon, ConflictPercentageAllowed, MaximumConflictInstances as Exchange has them.
--   Policy words (0/1, empty when not read): ExternalMessages (ProcessExternalMeetingMessages: meeting messages from outside the organisation are processed), DeleteSubject (the subject of a booking is removed),
--                   AddOrganizerToSubject, RemovePrivateProperty, DeleteComments, DeleteNonCalendarItems, ForwardRequestsToDelegates, AddAdditionalResponse. AdditionalResponseSet is 1 when
--                   the text of the additional response is filled; the text is the customer's own and is not interpreted or shown.
--   Outsiders       Open to outsiders (external messages processed and everyone books without approval), Outside messages processed, booking limited (not everyone books without approval), Closed to outsiders, Not read yet.
--   SubjectState    Subject deleted, Subject kept and readable by everyone (the Default calendar permission shows it), Subject kept, free/busy only, Subject kept, calendar permission not read yet, Not read yet.
--   Flags (0/1, only where BookingRead = 1): NoAutoProcessing; NobodyCanBook (mode Nobody can book, or a request path as the only way and no working approver);
--   NoApprover (a request path and no approver at all, while the mailbox is AutoAccept); ApproverDisabled; ApproverGone; OnlyDisabledApprovers (approvers exist and none works); ConflictsAllowed;
--   WideWindow (WindowDays over WideWindowDays); LongDuration (MaxDurationMinutes over LongDurationMinutes); OpenToOutsiders; SubjectOpen (subject kept and readable by everyone);
--   OpenSeries (recurring meetings allowed and the scheduling horizon not enforced: a series may have no end; Exchange has no flag for it, this is the reading). FullAccessFlag and SendAsFlag need their feeds to have read the mailbox.
DROP VIEW IF EXISTS Room_Booking;
CREATE VIEW Room_Booking AS
WITH st AS MATERIALIZED (SELECT WideWindowDays, LongDurationMinutes FROM Room_Setting),
     ap AS MATERIALIZED (
         SELECT RoomKey, SUM(CASE WHEN Problem = 'Disabled account' THEN 1 ELSE 0 END) AS Disabled, SUM(CASE WHEN Problem IN ('Deleted account', 'Not found') THEN 1 ELSE 0 END) AS Gone
         FROM Room_Approver WHERE Role = 'Approver' GROUP BY RoomKey),
     fa AS MATERIALIZED (SELECT RoomKey, COUNT(*) AS N FROM Room_FullAccess GROUP BY RoomKey),
     sa AS MATERIALIZED (SELECT RoomKey, COUNT(*) AS N FROM Room_SendAs GROUP BY RoomKey),
     ca AS MATERIALIZED (SELECT * FROM Room_CalendarAccess),
     b AS (
         SELECT lower(m.UserPrincipalName) AS RoomKey, m.UserPrincipalName, m.DisplayName, m.RecipientTypeDetails,
                CASE WHEN c.Mailbox IS NULL THEN 0 ELSE 1 END AS BookingRead, COALESCE(v.State, 'Not read yet') AS BookingState,
                CASE WHEN pv.State = 'Active' THEN 1 ELSE 0 END AS FullAccessRead,
                c.AutomateProcessing AS Automate,
                CASE WHEN lower(CAST(c.AllBookInPolicy AS TEXT)) IN ('1', 'true') THEN 1 ELSE 0 END AS AllBook,
                CASE WHEN lower(CAST(c.AllRequestInPolicy AS TEXT)) IN ('1', 'true') THEN 1 ELSE 0 END AS AllRequestIn,
                CASE WHEN lower(CAST(c.AllRequestOutOfPolicy AS TEXT)) IN ('1', 'true') THEN 1 ELSE 0 END AS AllRequestOut,
                CASE WHEN json_valid(c.BookInPolicy) THEN json_array_length(c.BookInPolicy) ELSE 0 END AS BookInCount,
                CASE WHEN json_valid(c.RequestInPolicy) THEN json_array_length(c.RequestInPolicy) ELSE 0 END AS RequestInCount,
                CASE WHEN json_valid(c.RequestOutOfPolicy) THEN json_array_length(c.RequestOutOfPolicy) ELSE 0 END AS RequestOutCount,
                CASE WHEN json_valid(c.ResourceDelegates) THEN json_array_length(c.ResourceDelegates) ELSE 0 END AS ApproverCount,
                CAST(c.BookingWindowInDays AS INTEGER) AS WindowDays, CAST(c.MaximumDurationInMinutes AS INTEGER) AS MaxDurationMinutes,
                CASE WHEN lower(CAST(c.AllowConflicts AS TEXT)) IN ('1', 'true') THEN 1 ELSE 0 END AS AllowConflicts,
                CASE WHEN lower(CAST(c.AllowRecurringMeetings AS TEXT)) IN ('1', 'true') THEN 1 WHEN c.AllowRecurringMeetings IS NULL THEN NULL ELSE 0 END AS AllowRecurring,
                CASE WHEN lower(CAST(c.ScheduleOnlyDuringWorkHours AS TEXT)) IN ('1', 'true') THEN 1 WHEN c.ScheduleOnlyDuringWorkHours IS NULL THEN NULL ELSE 0 END AS WorkHoursOnly,
                CASE WHEN lower(CAST(c.EnforceSchedulingHorizon AS TEXT)) IN ('1', 'true') THEN 1 WHEN c.EnforceSchedulingHorizon IS NULL THEN NULL ELSE 0 END AS EnforceHorizon,
                CASE WHEN lower(CAST(c.ProcessExternalMeetingMessages AS TEXT)) IN ('1', 'true') THEN 1 WHEN c.ProcessExternalMeetingMessages IS NULL THEN NULL ELSE 0 END AS ExternalMessages,
                CASE WHEN lower(CAST(c.DeleteSubject AS TEXT)) IN ('1', 'true') THEN 1 WHEN c.DeleteSubject IS NULL THEN NULL ELSE 0 END AS DeleteSubject,
                CASE WHEN lower(CAST(c.AddOrganizerToSubject AS TEXT)) IN ('1', 'true') THEN 1 WHEN c.AddOrganizerToSubject IS NULL THEN NULL ELSE 0 END AS AddOrganizerToSubject,
                CASE WHEN lower(CAST(c.RemovePrivateProperty AS TEXT)) IN ('1', 'true') THEN 1 WHEN c.RemovePrivateProperty IS NULL THEN NULL ELSE 0 END AS RemovePrivateProperty,
                CASE WHEN lower(CAST(c.DeleteComments AS TEXT)) IN ('1', 'true') THEN 1 WHEN c.DeleteComments IS NULL THEN NULL ELSE 0 END AS DeleteComments,
                CASE WHEN lower(CAST(c.DeleteNonCalendarItems AS TEXT)) IN ('1', 'true') THEN 1 WHEN c.DeleteNonCalendarItems IS NULL THEN NULL ELSE 0 END AS DeleteNonCalendarItems,
                CASE WHEN lower(CAST(c.ForwardRequestsToDelegates AS TEXT)) IN ('1', 'true') THEN 1 WHEN c.ForwardRequestsToDelegates IS NULL THEN NULL ELSE 0 END AS ForwardRequestsToDelegates,
                CASE WHEN lower(CAST(c.AddAdditionalResponse AS TEXT)) IN ('1', 'true') THEN 1 WHEN c.AddAdditionalResponse IS NULL THEN NULL ELSE 0 END AS AddAdditionalResponse,
                CASE WHEN c.Mailbox IS NULL THEN NULL WHEN NULLIF(trim(c.AdditionalResponse), '') IS NULL THEN 0 ELSE 1 END AS AdditionalResponseSet,
                CAST(c.ConflictPercentageAllowed AS INTEGER) AS ConflictPercentageAllowed, CAST(c.MaximumConflictInstances AS INTEGER) AS MaximumConflictInstances,
                COALESCE(ap.Disabled, 0) AS DisabledApprovers, COALESCE(ap.Gone, 0) AS GoneApprovers, COALESCE(fa.N, 0) AS FullAccessEntries, COALESCE(sa.N, 0) AS SendAsEntries,
                COALESCE(ca.FolderRead, 0) AS FolderRead, ca.DefaultLevel, ca.SubjectReadable, ca.DelegateCount
         FROM Exo_Mailbox_Current m
         LEFT JOIN Exo_CalendarProcessing_Current c ON c.Mailbox = m.UserPrincipalName COLLATE NOCASE
         LEFT JOIN Exo_CalendarProcessingVisit_Current v ON v.Mailbox = m.UserPrincipalName COLLATE NOCASE
         LEFT JOIN Exo_MailboxPermissionVisit_Current pv ON pv.Mailbox = m.UserPrincipalName COLLATE NOCASE
         LEFT JOIN ap ON ap.RoomKey = lower(m.UserPrincipalName)
         LEFT JOIN fa ON fa.RoomKey = lower(m.UserPrincipalName)
         LEFT JOIN sa ON sa.RoomKey = lower(m.UserPrincipalName)
         LEFT JOIN ca ON ca.RoomKey = lower(m.UserPrincipalName)
         WHERE m.RecipientTypeDetails IN ('RoomMailbox', 'EquipmentMailbox') AND m.UserPrincipalName IS NOT NULL AND trim(m.UserPrincipalName) <> ''),
     r AS (
         SELECT b.*, CASE WHEN b.AllRequestIn = 1 OR b.RequestInCount > 0 OR b.AllRequestOut = 1 OR b.RequestOutCount > 0 THEN 1 ELSE 0 END AS RequestPath,
                b.ApproverCount - b.DisabledApprovers - b.GoneApprovers AS WorkingApprovers
         FROM b),
     m AS (
         SELECT r.*, CASE WHEN r.BookingRead = 0 THEN 'Not read yet'
                          WHEN COALESCE(r.Automate, '') <> 'AutoAccept' THEN 'No automatic processing'
                          WHEN r.AllBook = 1 THEN 'Auto-accept, everyone'
                          WHEN r.BookInCount > 0 AND r.RequestPath = 0 THEN 'Auto-accept for listed people'
                          WHEN r.BookInCount > 0 THEN 'Listed people book, others ask'
                          WHEN r.RequestPath = 1 THEN 'Approval required'
                          ELSE 'Nobody can book' END AS BookingMode
         FROM r)
SELECT
    m.RoomKey, m.UserPrincipalName, m.DisplayName, CASE m.RecipientTypeDetails WHEN 'RoomMailbox' THEN 'Room' ELSE 'Equipment' END AS Kind,
    m.BookingRead, m.BookingState, m.FullAccessRead, m.Automate AS AutomateProcessing, m.BookingMode,
    CASE m.BookingMode WHEN 'Not read yet' THEN 'Not read yet' WHEN 'No automatic processing' THEN 'Not applicable' WHEN 'Auto-accept, everyone' THEN 'Everyone'
         WHEN 'Auto-accept for listed people' THEN 'Listed people' WHEN 'Listed people book, others ask' THEN 'Listed people' WHEN 'Approval required' THEN 'Approvers decide' ELSE 'Nobody' END AS WhoMayBook,
    m.AllBook, m.AllRequestIn, m.AllRequestOut, m.BookInCount, m.RequestInCount, m.RequestOutCount, m.ApproverCount, m.RequestPath,
    m.DisabledApprovers, m.GoneApprovers, m.WorkingApprovers, m.FullAccessEntries,
    m.WindowDays, m.MaxDurationMinutes, m.AllowConflicts, m.AllowRecurring, m.WorkHoursOnly,
    CASE WHEN m.BookingRead = 1 AND m.BookingMode = 'No automatic processing' THEN 1 ELSE 0 END AS NoAutoProcessing,
    CASE WHEN m.BookingRead = 1 AND (m.BookingMode = 'Nobody can book' OR (m.BookingMode = 'Approval required' AND m.WorkingApprovers <= 0)) THEN 1 ELSE 0 END AS NobodyCanBook,
    CASE WHEN m.BookingRead = 1 AND m.Automate = 'AutoAccept' AND m.RequestPath = 1 AND m.ApproverCount = 0 THEN 1 ELSE 0 END AS NoApprover,
    CASE WHEN m.BookingRead = 1 AND m.DisabledApprovers > 0 THEN 1 ELSE 0 END AS ApproverDisabled,
    CASE WHEN m.BookingRead = 1 AND m.GoneApprovers > 0 THEN 1 ELSE 0 END AS ApproverGone,
    CASE WHEN m.BookingRead = 1 AND m.AllowConflicts = 1 THEN 1 ELSE 0 END AS ConflictsAllowed,
    CASE WHEN m.BookingRead = 1 AND m.WindowDays > st.WideWindowDays THEN 1 ELSE 0 END AS WideWindow,
    CASE WHEN m.BookingRead = 1 AND m.MaxDurationMinutes > st.LongDurationMinutes THEN 1 ELSE 0 END AS LongDuration,
    -- the fields added with the rooms report 2.0 (every policy field Exchange returns, the folder permission and Send As readings)
    m.EnforceHorizon AS EnforceSchedulingHorizon, m.ConflictPercentageAllowed, m.MaximumConflictInstances,
    m.ExternalMessages, m.DeleteSubject, m.AddOrganizerToSubject, m.RemovePrivateProperty, m.DeleteComments, m.DeleteNonCalendarItems, m.ForwardRequestsToDelegates,
    m.AddAdditionalResponse, m.AdditionalResponseSet,
    m.FolderRead AS CalendarFolderRead, COALESCE(m.DefaultLevel, 'Not read yet') AS DefaultCalendarLevel, m.DelegateCount, m.SendAsEntries,
    CASE WHEN m.FullAccessEntries > 0 THEN 'Full access held' WHEN m.FullAccessRead = 0 THEN 'Not read yet' WHEN m.FolderRead = 1 AND COALESCE(m.DelegateCount, 0) > 0 THEN 'Delegates only'
         WHEN m.FolderRead = 1 THEN 'Neither' ELSE 'Not read yet' END AS AccessState,
    CASE WHEN m.BookingRead = 0 THEN 'Not read yet' WHEN m.ExternalMessages = 1 AND m.AllBook = 1 AND m.Automate = 'AutoAccept' THEN 'Open to outsiders'
         WHEN m.ExternalMessages = 1 THEN 'Outside messages processed, booking limited' ELSE 'Closed to outsiders' END AS Outsiders,
    CASE WHEN m.BookingRead = 0 THEN 'Not read yet' WHEN m.DeleteSubject = 1 THEN 'Subject deleted'
         WHEN m.FolderRead = 0 THEN 'Subject kept, calendar permission not read yet' WHEN m.SubjectReadable = 1 THEN 'Subject kept and readable by everyone' ELSE 'Subject kept, free/busy only' END AS SubjectState,
    CASE WHEN m.BookingRead = 1 AND m.ApproverCount > 0 AND m.WorkingApprovers <= 0 THEN 1 ELSE 0 END AS OnlyDisabledApprovers,
    CASE WHEN m.BookingRead = 1 AND m.ExternalMessages = 1 AND m.AllBook = 1 AND m.Automate = 'AutoAccept' THEN 1 ELSE 0 END AS OpenToOutsiders,
    CASE WHEN m.BookingRead = 1 AND COALESCE(m.DeleteSubject, 0) = 0 AND m.FolderRead = 1 AND m.SubjectReadable = 1 THEN 1 ELSE 0 END AS SubjectOpen,
    CASE WHEN m.BookingRead = 1 AND COALESCE(m.DeleteSubject, 0) = 0 AND m.FolderRead = 0 THEN 1 ELSE 0 END AS SubjectUnknown,
    CASE WHEN m.BookingRead = 1 AND m.AllowRecurring = 1 AND m.EnforceHorizon = 0 THEN 1 ELSE 0 END AS OpenSeries,
    CASE WHEN m.FullAccessRead = 1 AND m.FullAccessEntries > 0 THEN 1 ELSE 0 END AS FullAccessFlag,
    CASE WHEN m.SendAsEntries > 0 THEN 1 ELSE 0 END AS SendAsFlag,
    CASE WHEN m.BookingRead = 0 THEN 'Not read yet' WHEN m.WindowDays IS NULL THEN 'Not known' WHEN m.WindowDays <= 30 THEN 'Up to 30 days' WHEN m.WindowDays <= 90 THEN '31 to 90 days' WHEN m.WindowDays <= 180 THEN '91 to 180 days' WHEN m.WindowDays <= 365 THEN '181 to 365 days' ELSE 'Over 365 days' END AS WindowBand
FROM m CROSS JOIN st;

-- One row per licence held by the account of a room or equipment mailbox (Entra_UserLicense, matched on the mailbox's object id).
--   Class       'Room licence' for a licence made for rooms and shared devices: the part number holds ROOM or MTR_ or SHARED_DEVICE (Microsoft Teams Rooms and
--               Teams shared device licences; VERIFY ON TENANT against the part numbers of the tenant), unless Setup_RoomLicenceClass (SkuPartNumber, Class) says otherwise.
--               Class values there: Room, Basic or Pro (a room licence, the last two with their tier), Other (a user licence), Person (a user licence that only works for a person
--               who signs in: the customer says which part numbers these are; without a row none is Person). Every other licence is 'Other licence': a room mailbox needs no user licence for booking.
--   Tier        Basic or Pro when the class table says so, else when the part number says basic or pro or prem (a signal from the name, overridden by the class table); 'Room licence, tier not told'
--               for any other room licence; empty for an Other licence.
--   PersonOnly  1 when the class table says Person.
--   AssignmentKind  Group (the licence comes from a licensing group: take the room out of the group) or Direct (remove the licence from the account).
--   SkuPartNumber is the SkuId when Entra_License has no row for it (a licence the tenant no longer holds).
DROP VIEW IF EXISTS Room_Licence;
CREATE VIEW Room_Licence AS
WITH r AS MATERIALIZED (
         SELECT lower(UserPrincipalName) AS RoomKey, lower(ExternalDirectoryObjectId) AS Oid, DisplayName,
                CASE RecipientTypeDetails WHEN 'RoomMailbox' THEN 'Room' ELSE 'Equipment' END AS Kind
         FROM Exo_Mailbox_Current WHERE RecipientTypeDetails IN ('RoomMailbox', 'EquipmentMailbox') AND ExternalDirectoryObjectId IS NOT NULL AND trim(ExternalDirectoryObjectId) <> ''),
     l AS MATERIALIZED (SELECT lower(skuId) AS SkuId, skuPartNumber AS Part FROM Entra_License_Current),
     cl AS MATERIALIZED (SELECT lower(trim(SkuPartNumber)) AS P, MIN(lower(trim(Class))) AS Class FROM Setup_RoomLicenceClass WHERE SkuPartNumber IS NOT NULL AND trim(SkuPartNumber) <> '' AND Class IS NOT NULL GROUP BY lower(trim(SkuPartNumber))),
     x AS (
         SELECT r.RoomKey, r.DisplayName, r.Kind, lower(ul.SkuId) AS SkuId, ul.AssignedByGroup, ul.State, ul.Error, COALESCE(l.Part, ul.SkuId) AS Part
         FROM r JOIN Entra_UserLicense_Current ul ON ul.UserId = r.Oid COLLATE NOCASE
         LEFT JOIN l ON l.SkuId = lower(ul.SkuId)),
     y AS (
         SELECT x.*, cl.Class AS C,
                CASE WHEN cl.Class IN ('room', 'room licence', 'basic', 'pro') THEN 1 WHEN cl.Class IS NOT NULL THEN 0
                     WHEN instr(lower(x.Part), 'room') > 0 OR instr(lower(x.Part), 'mtr_') > 0 OR instr(lower(x.Part), 'shared_device') > 0 THEN 1 ELSE 0 END AS IsRoom
         FROM x LEFT JOIN cl ON cl.P = lower(trim(x.Part)))
SELECT y.RoomKey, y.DisplayName AS RoomName, y.Kind, y.SkuId, y.Part AS SkuPartNumber,
       CASE WHEN y.IsRoom = 1 THEN 'Room licence' ELSE 'Other licence' END AS Class,
       CASE WHEN y.IsRoom = 0 THEN NULL WHEN y.C = 'basic' THEN 'Basic' WHEN y.C = 'pro' THEN 'Pro'
            WHEN y.C IS NULL AND instr(lower(y.Part), 'basic') > 0 THEN 'Basic'
            WHEN y.C IS NULL AND (instr(lower(y.Part), '_pro') > 0 OR instr(lower(y.Part), 'prem') > 0) THEN 'Pro'
            ELSE 'Room licence, tier not told' END AS Tier,
       CASE WHEN y.C = 'person' THEN 1 ELSE 0 END AS PersonOnly,
       CASE WHEN y.AssignedByGroup IS NULL OR trim(y.AssignedByGroup) = '' THEN 'Direct' ELSE 'Group' END AS AssignmentKind,
       y.AssignedByGroup, y.State, y.Error
FROM y;

-- The price in force of each licence the rooms report knows, from the price list of the licences report (Setup_LicencePrice: SkuPartNumber, YearlyPrice, Currency, ValidFrom; one price list per tenant,
-- loaded once). The price in force is the row with the newest ValidFrom that is not after the data date (Room_DataDate), as in Licence_Price. No usable row: no price, never 0.
-- Money is only ever from this list: a view of this report never shows a price that was not loaded. Prices of different currencies are never added up.
-- A price is a figure in a currency: a row whose Currency is empty is NOT USED (the licence counts as not priced, as in the licences pack); Room_Counter.PriceRowsNoCurrency says how many rows were left out.
DROP VIEW IF EXISTS Room_LicencePrice;
CREATE VIEW Room_LicencePrice AS
WITH pr AS MATERIALIZED (
        SELECT lower(trim(SkuPartNumber)) AS K, CAST(trim(YearlyPrice) AS REAL) AS YearlyPrice, upper(trim(Currency)) AS Currency, VK AS ValidFrom,
               ROW_NUMBER() OVER (PARTITION BY lower(trim(SkuPartNumber)) ORDER BY VK DESC, Rid DESC) AS Rn
        FROM (SELECT *, rowid AS Rid, CASE WHEN ValidFrom IS NULL OR trim(ValidFrom) = '' THEN '0000-00-00' ELSE date(trim(ValidFrom)) END AS VK FROM Setup_LicencePrice)
        WHERE SkuPartNumber IS NOT NULL AND trim(SkuPartNumber) <> '' AND YearlyPrice IS NOT NULL
          AND trim(YearlyPrice) GLOB '*[0-9]*' AND trim(YearlyPrice) NOT GLOB '*[^0-9.]*'
          AND length(trim(YearlyPrice)) - length(replace(trim(YearlyPrice), '.', '')) <= 1
          AND NULLIF(upper(trim(Currency)), '') IS NOT NULL
          AND VK IS NOT NULL AND VK <= (SELECT AsOfDate FROM Room_DataDate))
SELECT K AS SkuKey, YearlyPrice, Currency, CASE WHEN ValidFrom = '0000-00-00' THEN NULL ELSE ValidFrom END AS ValidFrom FROM pr WHERE Rn = 1;

-- One row per licence held by a room account with its outcome, the one vocabulary of seats (as in the licences report):
--   Dead (display text "Dead: cannot be used")  a licence the class table marks Person (it only works for a person who signs in) on an account that cannot sign in. Paid in full, does nothing.
--   Oversized                         a user licence on a room account (rule LIC-OVERSIZED; it replaces LIC-RECLAIM): a room needs none for booking, a room device needs a room licence.
--   Merely entitled                   a room licence on a room that has a device and shows no booking in a window long enough to judge (JudgeMinDays). Always Check first. Needs devices: not collected.
--   Justified                         a room licence on a room with a device that is booked. Needs devices: not collected.
--   Cannot judge                      what the data does not tell: a room licence while devices are not collected (reason "devices not collected"), or a person-only licence on an account the user feed has not read.
--   Precedence: Dead, Oversized, Merely entitled, Justified; Cannot judge only where none of them can be told. A room licence is Cannot judge until a device feed exists.
--   Reason      the outcome in a sentence. Check   'Check first' for every outcome that proposes taking a licence away or that a person must look at; 'Not judged' for Cannot judge.
--   YearlyPrice, Currency  the price from the price list of the licence held; Saving what would be saved: Dead the whole price; Oversized the price less the price of RoomLicenceReplacement
--                          (empty, with SavingNote, while that setting is not set or not priced). Cannot judge never carries money: price, currency and saving are empty.
--   DirectoryEnabled  the account's enabled flag from the user feed (empty when the user feed has not read the account).
DROP VIEW IF EXISTS Room_LicenceSeat;
CREATE VIEW Room_LicenceSeat AS
WITH rp AS MATERIALIZED (SELECT p.YearlyPrice, p.Currency FROM Room_LicencePrice p WHERE p.SkuKey = (SELECT lower(RoomLicenceReplacement) FROM Room_Setting)),
     pr AS MATERIALIZED (SELECT * FROM Room_LicencePrice),
     i AS MATERIALIZED (SELECT RoomKey, DirectoryEnabled, Entity, EntityGroup, EntityLabel, EntityGroupLabel, Country, Site FROM Room_Inventory),
     s AS (
         SELECT l.*, i.DirectoryEnabled, i.Entity, i.EntityGroup, i.EntityLabel, i.EntityGroupLabel, i.Country, i.Site,
                CASE WHEN l.Class = 'Room licence' THEN 'Cannot judge'
                     WHEN l.PersonOnly = 1 AND i.DirectoryEnabled = 0 THEN 'Dead'
                     WHEN l.PersonOnly = 1 AND i.DirectoryEnabled IS NULL THEN 'Cannot judge'
                     ELSE 'Oversized' END AS Outcome
         FROM Room_Licence l LEFT JOIN i ON i.RoomKey = l.RoomKey)
SELECT s.RoomKey, s.RoomName, s.Kind, s.SkuId, s.SkuPartNumber, s.Class, s.Tier, s.PersonOnly, s.AssignmentKind, s.AssignedByGroup, s.State, s.Error,
       s.Outcome, CASE s.Outcome WHEN 'Dead' THEN 'Dead: cannot be used' ELSE s.Outcome END AS OutcomeLabel,
       CASE s.Outcome WHEN 'Dead' THEN 1 WHEN 'Oversized' THEN 2 WHEN 'Merely entitled' THEN 3 WHEN 'Justified' THEN 4 ELSE 5 END AS Precedence,
       CASE s.Outcome WHEN 'Dead' THEN 'a licence that only works for a person who signs in, on an account that cannot sign in'
                      WHEN 'Oversized' THEN 'a user licence on a room account'
                      WHEN 'Cannot judge' THEN CASE WHEN s.Class = 'Room licence' THEN 'devices not collected' ELSE 'the directory account has not been read' END END AS Reason,
       CASE WHEN s.Outcome = 'Cannot judge' THEN 'Not judged' ELSE 'Check first' END AS "Check",
       CASE WHEN s.Outcome IN ('Dead', 'Oversized') THEN pr.YearlyPrice END AS YearlyPrice, CASE WHEN s.Outcome IN ('Dead', 'Oversized') THEN pr.Currency END AS Currency,
       CASE WHEN s.Outcome = 'Dead' THEN pr.YearlyPrice
            WHEN s.Outcome = 'Oversized' AND pr.YearlyPrice IS NOT NULL AND rp.YearlyPrice IS NOT NULL AND rp.Currency = pr.Currency THEN pr.YearlyPrice - rp.YearlyPrice END AS Saving,
       CASE WHEN s.Outcome NOT IN ('Dead', 'Oversized') THEN NULL WHEN pr.YearlyPrice IS NULL THEN 'no price for this licence in the price list'
            WHEN s.Outcome = 'Oversized' AND rp.YearlyPrice IS NULL THEN 'the saving needs RoomLicenceReplacement set and priced' END AS SavingNote,
       s.DirectoryEnabled, s.Entity, s.EntityGroup, s.EntityLabel, s.EntityGroupLabel, s.Country, s.Site
FROM s LEFT JOIN pr ON pr.SkuKey = lower(trim(s.SkuPartNumber)) LEFT JOIN rp ON 1 = 1;

-- Unmet needs, one row per room account and kind of missing licence, kept apart from the seats (a need is not a seat outcome).
--   Need   'Room licence for a device': a room with a device and no room licence. Devices are not collected, so no room can be said to have one: every room account without a room licence is
--          listed with State Cannot judge and Reason "devices not collected". When a device feed exists the rooms with a device become real needs and the others leave the list.
DROP VIEW IF EXISTS Room_LicenceNeed;
CREATE VIEW Room_LicenceNeed AS
WITH h AS MATERIALIZED (SELECT DISTINCT RoomKey FROM Room_Licence WHERE Class = 'Room licence')
SELECT i.RoomKey, i.DisplayName AS RoomName, 'Room licence for a device' AS Need, 'Cannot judge' AS State, 'devices not collected' AS Reason, 'Not judged' AS "Check",
       i.EntityLabel, i.EntityGroupLabel, i.Country, i.Site
FROM Room_Inventory i
WHERE i.Kind = 'Room' AND i.RoomKey NOT IN (SELECT RoomKey FROM h);

-- What the licences held by room accounts cost, one row per room and currency (a room that holds licences priced in two currencies has two rows). Only from the loaded price list:
-- a licence with no price is counted in UnpricedSeats and adds nothing. This is the cost of holding, not a judgement: the outcome and the saving are in Room_LicenceSeat.
--   YearlyCost       the sum of the yearly prices of the seats. WindowDays, BookedHours   the free/busy window of the room in days and the hours booked in its working hours in that window.
--   CostPerBookedHour  YearlyCost scaled to the window (YearlyCost x WindowDays / 365) over BookedHours; empty without booked hours or a window.
--   NeverBooked      1 when the room is judged and shows no booking in the window; CostNeverBooked is then YearlyCost (the cost of a licensed room never booked in WindowDays days).
DROP VIEW IF EXISTS Room_LicenceCost;
CREATE VIEW Room_LicenceCost AS
WITH pr AS MATERIALIZED (SELECT * FROM Room_LicencePrice),
     c AS MATERIALIZED (
         SELECT l.RoomKey, pr.Currency AS Currency, SUM(pr.YearlyPrice) AS YearlyCost, COUNT(*) AS PricedSeats
         FROM Room_Licence l JOIN pr ON pr.SkuKey = lower(trim(l.SkuPartNumber)) GROUP BY l.RoomKey, pr.Currency),
     u AS MATERIALIZED (SELECT RoomKey, COUNT(*) AS Seats FROM Room_Licence GROUP BY RoomKey)
SELECT c.RoomKey, i.DisplayName AS RoomName, i.Entity, i.EntityGroup, i.EntityLabel, i.EntityGroupLabel, i.Country, i.Site, c.Currency, c.YearlyCost, c.PricedSeats, u.Seats - c.PricedSeats AS UnpricedSeats,
       ut.WindowDays, ut.BookedHours,
       CASE WHEN ut.BookedHours > 0 AND ut.WindowDays > 0 THEN ROUND(c.YearlyCost * ut.WindowDays / 365.0 / ut.BookedHours, 2) END AS CostPerBookedHour,
       CASE WHEN ut.UtilStatus = 'Never booked' THEN 1 ELSE 0 END AS NeverBooked, CASE WHEN ut.UtilStatus = 'Never booked' THEN c.YearlyCost END AS CostNeverBooked
FROM c JOIN u ON u.RoomKey = c.RoomKey JOIN Room_Inventory i ON i.RoomKey = c.RoomKey LEFT JOIN Room_Utilisation ut ON ut.RoomKey = c.RoomKey;

-- Membership of room lists: one row per list and room (Place_RoomListMember). RoomKey is the user principal name of the mailbox whose address the
-- member has (empty when no mailbox of the store has it: InStore = 0).
DROP VIEW IF EXISTS Room_ListMembership;
CREATE VIEW Room_ListMembership AS
WITH mb AS MATERIALIZED (SELECT lower(trim(PrimarySmtpAddress)) AS K, MIN(lower(UserPrincipalName)) AS RoomKey, MIN(DisplayName) AS Name FROM Exo_Mailbox_Current
                         WHERE RecipientTypeDetails IN ('RoomMailbox', 'EquipmentMailbox') AND PrimarySmtpAddress IS NOT NULL GROUP BY lower(trim(PrimarySmtpAddress)))
SELECT lower(trim(m.RoomListEmail)) AS ListKey, COALESCE(m.RoomListName, m.RoomListEmail) AS ListName, lower(trim(m.RoomEmail)) AS RoomEmail,
       mb.RoomKey, COALESCE(mb.Name, m.RoomDisplayName, m.RoomEmail) AS RoomName, CASE WHEN mb.K IS NULL THEN 0 ELSE 1 END AS InStore
FROM Place_RoomListMember_Current m LEFT JOIN mb ON mb.K = lower(trim(m.RoomEmail))
WHERE m.RoomListEmail IS NOT NULL AND m.RoomEmail IS NOT NULL AND trim(m.RoomEmail) <> '';

-- One row per room list (Place_RoomList). Members = distinct rooms in the list; MembersInStore = those that are mailboxes of the store; IsEmpty = 1 when
-- the list has no room; Buildings = distinct buildings of the member rooms (Places).
DROP VIEW IF EXISTS Room_ListSummary;
CREATE VIEW Room_ListSummary AS
WITH m AS MATERIALIZED (SELECT ListKey, RoomEmail, InStore FROM Room_ListMembership),
     g AS MATERIALIZED (SELECT ListKey, COUNT(DISTINCT RoomEmail) AS Members, COUNT(DISTINCT CASE WHEN InStore = 1 THEN RoomEmail END) AS InStore FROM m GROUP BY ListKey),
     pr AS MATERIALIZED (SELECT lower(trim(EmailAddress)) AS K, Building FROM Place_Room_Current),
     pb AS MATERIALIZED (SELECT m.ListKey, COUNT(DISTINCT NULLIF(trim(p.Building), '')) AS Buildings
                         FROM m JOIN pr p ON p.K = m.RoomEmail GROUP BY m.ListKey)
SELECT lower(trim(l.EmailAddress)) AS ListKey, COALESCE(l.DisplayName, l.EmailAddress) AS ListName, NULLIF(trim(l.City), '') AS City, NULLIF(trim(l.CountryOrRegion), '') AS Country,
       COALESCE(g.Members, 0) AS Members, COALESCE(g.InStore, 0) AS MembersInStore, COALESCE(pb.Buildings, 0) AS Buildings,
       CASE WHEN COALESCE(g.Members, 0) = 0 THEN 1 ELSE 0 END AS IsEmpty
FROM Place_RoomList_Current l LEFT JOIN g ON g.ListKey = lower(trim(l.EmailAddress)) LEFT JOIN pb ON pb.ListKey = lower(trim(l.EmailAddress))
WHERE l.EmailAddress IS NOT NULL AND trim(l.EmailAddress) <> '';

-- One row per room and day of the free/busy window, cut from the strings of Place_RoomSchedule (one row per room and window of up to 28 days) and with the working hours applied.
--   The availability string has one character per slot of IntervalMinutes (30), in UTC, from midnight of FirstDay: 0 free, 1 tentative, 2 busy, 3 out of office, 4 working elsewhere.
--   Day k of a row (k from 0 to DayCount - 1) is the date FirstDay plus k days and the characters k * 48 + 1 to k * 48 + 48 of the string.
--   The working week of a room, in this order (WeekSource says which; a complete week has days, a start and an end, the end after the start):
--     "customer's week for the country"  the row of Setup_RoomCountryWeek for the country of the room (Room_Inventory.Country, text compared without regard to case), when it is complete;
--     "room's own setting"               the working hours the room's calendar states (WorkDays, WorkStart, WorkEnd of the free/busy feed), when complete. An Exchange default (Monday to Friday) cannot be told
--                                        from a deliberate setting: the words say where the week came from, not that somebody chose it;
--     "default week"                     WorkStart, WorkEnd and WorkDays of Room_Setting.
--   Time zone: the TimeZone of the customer's row when it has one, else the zone the room's calendar states. The offset is that of Setup_RoomTimeZone (TimeZone, UtcOffsetMinutes) when the zone is there,
--   else DefaultUtcOffsetMinutes. OffsetSource says which. The offset is fixed (daylight saving is not followed), and a working window that would fall outside the UTC day is cut at midnight.
--   IsWorkday    the weekday of Day (the UTC date) is one of the working days of the room's week. WorkSlots = slots in the working window of a working day, else 0. WeekMask the working days as 7 characters, Monday first.
--   BusySlots, TentativeSlots   slots marked 2 and 1 inside that window. BusySlotsDay = slots marked 2 anywhere in the day (also outside working hours and on other days). DaySlots the 48 characters of the day.
--   RoomEmail is the address as the collector wrote it (lower case). A window of more than 100 days in one row is cut at 100.
DROP VIEW IF EXISTS Room_DayUsage;
CREATE VIEW Room_DayUsage AS
WITH RECURSIVE nums(i) AS (SELECT 0 UNION ALL SELECT i + 1 FROM nums WHERE i < 99),
     st AS MATERIALIZED (SELECT WorkStartMin, WorkEndMin, WorkDaysMask, DefaultUtcOffsetMinutes FROM Room_Setting),
     tz AS MATERIALIZED (SELECT lower(trim(TimeZone)) AS Z, MIN(CAST(trim(UtcOffsetMinutes) AS INTEGER)) AS Off FROM Setup_RoomTimeZone
                         WHERE TimeZone IS NOT NULL AND trim(TimeZone) <> '' AND trim(UtcOffsetMinutes) GLOB '[0-9+-]*' GROUP BY lower(trim(TimeZone))),
     cw0 AS MATERIALIZED (SELECT lower(trim(Country)) AS C, CASE WHEN instr(lower(COALESCE(WorkDays, '')), 'mon') > 0 THEN '1' ELSE '0' END || CASE WHEN instr(lower(COALESCE(WorkDays, '')), 'tue') > 0 THEN '1' ELSE '0' END || CASE WHEN instr(lower(COALESCE(WorkDays, '')), 'wed') > 0 THEN '1' ELSE '0' END || CASE WHEN instr(lower(COALESCE(WorkDays, '')), 'thu') > 0 THEN '1' ELSE '0' END || CASE WHEN instr(lower(COALESCE(WorkDays, '')), 'fri') > 0 THEN '1' ELSE '0' END || CASE WHEN instr(lower(COALESCE(WorkDays, '')), 'sat') > 0 THEN '1' ELSE '0' END || CASE WHEN instr(lower(COALESCE(WorkDays, '')), 'sun') > 0 THEN '1' ELSE '0' END AS Mask, CASE WHEN trim(COALESCE(WorkStart, '')) GLOB '[0-9][0-9]:[0-9][0-9]*' THEN CAST(substr(trim(WorkStart), 1, 2) AS INTEGER) * 60 + CAST(substr(trim(WorkStart), 4, 2) AS INTEGER) END AS S, CASE WHEN trim(COALESCE(WorkEnd, '')) GLOB '[0-9][0-9]:[0-9][0-9]*' THEN CAST(substr(trim(WorkEnd), 1, 2) AS INTEGER) * 60 + CAST(substr(trim(WorkEnd), 4, 2) AS INTEGER) END AS E, NULLIF(trim(TimeZone), '') AS Zraw
                          FROM Setup_RoomCountryWeek WHERE Country IS NOT NULL AND trim(Country) <> ''),
     cw AS MATERIALIZED (SELECT C, MIN(Mask) AS Mask, MIN(S) AS S, MIN(E) AS E, MIN(Zraw) AS Zraw FROM cw0 WHERE Mask <> '0000000' AND S IS NOT NULL AND E IS NOT NULL AND E > S GROUP BY C),
     rc AS MATERIALIZED (SELECT lower(trim(PrimarySmtpAddress)) AS K, lower(trim(Country)) AS C FROM Room_Inventory WHERE Country IS NOT NULL AND PrimarySmtpAddress IS NOT NULL AND EXISTS (SELECT 1 FROM cw)),
     b0 AS MATERIALIZED (
         SELECT d.RoomEmail, d.FirstDay, CAST(d.DayCount AS INTEGER) AS DayCount, d.AvailabilityView AS AV, COALESCE(CAST(d.IntervalMinutes AS INTEGER), 30) AS Iv, d.WorkTimeZone,
                (CAST(strftime('%w', d.FirstDay) AS INTEGER) + 6) % 7 AS Iso0,
                CASE WHEN instr(lower(COALESCE(d.WorkDays, '')), 'mon') > 0 THEN '1' ELSE '0' END || CASE WHEN instr(lower(COALESCE(d.WorkDays, '')), 'tue') > 0 THEN '1' ELSE '0' END || CASE WHEN instr(lower(COALESCE(d.WorkDays, '')), 'wed') > 0 THEN '1' ELSE '0' END || CASE WHEN instr(lower(COALESCE(d.WorkDays, '')), 'thu') > 0 THEN '1' ELSE '0' END || CASE WHEN instr(lower(COALESCE(d.WorkDays, '')), 'fri') > 0 THEN '1' ELSE '0' END || CASE WHEN instr(lower(COALESCE(d.WorkDays, '')), 'sat') > 0 THEN '1' ELSE '0' END || CASE WHEN instr(lower(COALESCE(d.WorkDays, '')), 'sun') > 0 THEN '1' ELSE '0' END AS OMask, CASE WHEN trim(COALESCE(d.WorkStart, '')) GLOB '[0-9][0-9]:[0-9][0-9]*' THEN CAST(substr(trim(d.WorkStart), 1, 2) AS INTEGER) * 60 + CAST(substr(trim(d.WorkStart), 4, 2) AS INTEGER) END AS OS, CASE WHEN trim(COALESCE(d.WorkEnd, '')) GLOB '[0-9][0-9]:[0-9][0-9]*' THEN CAST(substr(trim(d.WorkEnd), 1, 2) AS INTEGER) * 60 + CAST(substr(trim(d.WorkEnd), 4, 2) AS INTEGER) END AS OE,
                cw.Mask AS CMask, cw.S AS CS, cw.E AS CE, cw.Zraw AS CZ
         FROM Place_RoomSchedule_Current d LEFT JOIN rc ON rc.K = d.RoomEmail LEFT JOIN cw ON cw.C = rc.C
         WHERE d.AvailabilityView IS NOT NULL AND d.RoomEmail IS NOT NULL AND d.FirstDay GLOB '[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]' AND CAST(d.IntervalMinutes AS INTEGER) BETWEEN 5 AND 1440),
     b AS MATERIALIZED (
         SELECT b0.*,
                CASE WHEN b0.CMask IS NOT NULL THEN 'customer''s week for the country'
                     WHEN b0.OMask <> '0000000' AND b0.OS IS NOT NULL AND b0.OE IS NOT NULL AND b0.OE > b0.OS THEN 'room''s own setting' ELSE 'default week' END AS WeekSource,
                COALESCE(b0.CZ, b0.WorkTimeZone) AS ZoneText
         FROM b0),
     w AS MATERIALIZED (
         SELECT b.*, CASE b.WeekSource WHEN 'customer''s week for the country' THEN b.CMask WHEN 'room''s own setting' THEN b.OMask ELSE st.WorkDaysMask END AS Mask,
                CASE b.WeekSource WHEN 'customer''s week for the country' THEN b.CS WHEN 'room''s own setting' THEN b.OS ELSE st.WorkStartMin END AS S,
                CASE b.WeekSource WHEN 'customer''s week for the country' THEN b.CE WHEN 'room''s own setting' THEN b.OE ELSE st.WorkEndMin END AS E,
                st.DefaultUtcOffsetMinutes AS Def, tz.Off AS TzOff
         FROM b CROSS JOIN st LEFT JOIN tz ON tz.Z = lower(trim(b.ZoneText))),
     sp AS MATERIALIZED (
         SELECT w.*, COALESCE(w.TzOff, w.Def) AS Off,
                CASE WHEN w.TzOff IS NOT NULL THEN 'Time zone table' WHEN w.ZoneText IS NULL OR trim(w.ZoneText) = '' THEN 'Default, no zone stated' ELSE 'Default, zone not in table' END AS OffSource,
                MAX(0, MIN(1440 / w.Iv, (w.E - COALESCE(w.TzOff, w.Def)) / w.Iv)) - MAX(0, MIN(1440 / w.Iv, (w.S - COALESCE(w.TzOff, w.Def)) / w.Iv)) AS N,
                MAX(0, MIN(1440 / w.Iv, (w.S - COALESCE(w.TzOff, w.Def)) / w.Iv)) AS A
         FROM w)
SELECT sp.RoomEmail, date(sp.FirstDay, '+' || nums.i || ' days') AS Day, (sp.Iso0 + nums.i) % 7 + 1 AS Weekday,
       CASE (sp.Iso0 + nums.i) % 7 WHEN 0 THEN 'Mon' WHEN 1 THEN 'Tue' WHEN 2 THEN 'Wed' WHEN 3 THEN 'Thu' WHEN 4 THEN 'Fri' WHEN 5 THEN 'Sat' ELSE 'Sun' END AS WeekdayName,
       CASE WHEN substr(sp.Mask, (sp.Iso0 + nums.i) % 7 + 1, 1) = '1' THEN 1 ELSE 0 END AS IsWorkday,
       CASE WHEN substr(sp.Mask, (sp.Iso0 + nums.i) % 7 + 1, 1) = '1' AND sp.N > 0 THEN sp.N ELSE 0 END AS WorkSlots,
       CASE WHEN substr(sp.Mask, (sp.Iso0 + nums.i) % 7 + 1, 1) = '1' AND sp.N > 0 THEN sp.N - length(replace(substr(sp.AV, nums.i * (1440 / sp.Iv) + sp.A + 1, sp.N), '2', '')) ELSE 0 END AS BusySlots,
       CASE WHEN substr(sp.Mask, (sp.Iso0 + nums.i) % 7 + 1, 1) = '1' AND sp.N > 0 THEN sp.N - length(replace(substr(sp.AV, nums.i * (1440 / sp.Iv) + sp.A + 1, sp.N), '1', '')) ELSE 0 END AS TentativeSlots,
       length(substr(sp.AV, nums.i * (1440 / sp.Iv) + 1, 1440 / sp.Iv)) - length(replace(substr(sp.AV, nums.i * (1440 / sp.Iv) + 1, 1440 / sp.Iv), '2', '')) AS BusySlotsDay,
       sp.Iv AS IntervalMinutes, sp.Off AS OffsetMinutes, sp.OffSource AS OffsetSource, sp.ZoneText AS WorkTimeZone,
       sp.WeekSource AS WeekSource, sp.Mask AS WeekMask, sp.S AS WeekStartMin, sp.E AS WeekEndMin,
       substr(sp.AV, nums.i * (1440 / sp.Iv) + 1, 1440 / sp.Iv) AS DaySlots
FROM sp JOIN nums ON nums.i < sp.DayCount AND length(sp.AV) >= (nums.i + 1) * (1440 / sp.Iv);

-- One row per room: how much it is booked inside working hours over the free/busy window (Room_DayUsage), and its location. Every figure is over the window the row states.
--   WindowDays  the days of the free/busy window the room has data for (the collector's daysBack, default 28, plus daysAhead); DaysWithData is the same number. BookedHours the hours booked inside working hours in it.
--   ObservedDays  the days the room can be judged on: the window, but no more than the age of the mailbox (a room created 3 days ago has 3 days, not 28). Judged = 1 when ObservedDays is at least
--                 UtilMinDays (7) and the mailbox is at least JudgeMinDays old (UtilMinDays, or the larger NewRoomGraceDays when that is set, "not set" by default). A room that is not judged says
--                 "Too little data" and starts no finding: nothing fires on a new room in its first week.
--   UtilStatus  No data (no day of the room in the feed, or no working hour in the window), Too little data (days exist but ObservedDays is under JudgeMinDays), Never booked (no busy slot in the whole window,
--               working hours or not), Booked.
--   BookedPercent  busy slots over working slots of the working days, one decimal. BusyHoursPerWorkday = busy hours over the working days of the window.
--   Band        No data, Too little data, Never booked, Low (under LowBelowPercent), Medium, High (from HighFromPercent); the limits are in Room_Setting.
--   LastBookedDay, DaysSinceBooked   the latest day with a busy slot in the window (UTC date), and the days from it to the data date of the free/busy feed (Room_DataDate.ScheduleDate); empty when never booked in the window.
--   TentativeSlots, BusyOutsideSlots   tentative slots inside working hours; busy slots outside working hours or on non-working days.
--   WeekSource, WeekDays, WorkStart, WorkEnd, WorkTimeZone   the week used ("room's own setting", "customer's week for the country", "default week", see Room_DayUsage) and its days and hours (local time).
--   DefaultZoneDays   days whose working window used the default offset (the room states no zone, or a zone that Setup_RoomTimeZone does not list): the share is then a guess.
--   WeekUnknown  1 when the room has data and either its week is the default week or its zone is not in the table (WEEK-UNKNOWN).
--   NeverFlag, UnusedFlag  Judged and no busy slot: UnusedFlag when ObservedDays is also at least UnusedDays (USE-UNUSED, which then replaces USE-NEVER: one situation is reported once); else NeverFlag (USE-NEVER).
--   FeedState   what the free/busy feed says about the room: Active, Error plus the code Graph gave (an unknown or unreadable room), NotReturned, UnexpectedLength, or Not read yet.
--   Statement   one sentence that names the window in days.
--   A room that the free/busy feed never read has no days and says No data. Rooms only: equipment is not read.
DROP VIEW IF EXISTS Room_Utilisation;
CREATE VIEW Room_Utilisation AS
WITH st AS MATERIALIZED (SELECT LowBelowPercent, HighFromPercent, UtilMinDays, JudgeMinDays, UnusedDays FROM Room_Setting),
     d AS MATERIALIZED (SELECT RoomEmail, Day, IsWorkday, WorkSlots, BusySlots, TentativeSlots, BusySlotsDay, IntervalMinutes, OffsetSource, WorkTimeZone, WeekSource, WeekMask, WeekStartMin, WeekEndMin FROM Room_DayUsage),
     dd AS MATERIALIZED (SELECT ScheduleDate FROM Room_DataDate),
     fv AS MATERIALIZED (SELECT lower(trim(RoomEmail)) AS K, MIN(State) AS State, MIN(ErrorCode) AS ErrorCode FROM Place_RoomScheduleVisit_Current WHERE RoomEmail IS NOT NULL GROUP BY lower(trim(RoomEmail))),
     u AS MATERIALIZED (
         SELECT RoomEmail, COUNT(*) AS DaysWithData, SUM(IsWorkday) AS WorkDays, SUM(WorkSlots) AS WorkSlots, SUM(BusySlots) AS BusySlots, SUM(TentativeSlots) AS TentativeSlots,
                SUM(BusySlotsDay) AS BusyAllSlots, MAX(CASE WHEN BusySlotsDay > 0 THEN Day END) AS LastBooked, MIN(Day) AS FirstDay, MAX(Day) AS LastDay, MAX(IntervalMinutes) AS Iv,
                SUM(CASE WHEN OffsetSource <> 'Time zone table' THEN 1 ELSE 0 END) AS DefaultZoneDays, MIN(WorkTimeZone) AS Zone,
                MIN(WeekSource) AS WeekSource, MIN(WeekMask) AS WeekMask, MIN(WeekStartMin) AS WeekStartMin, MIN(WeekEndMin) AS WeekEndMin
         FROM d GROUP BY RoomEmail COLLATE NOCASE),
     r AS (
         SELECT i.RoomKey, i.UserPrincipalName, i.DisplayName, i.Building, i.City, i.Country, i.Capacity, i.CapacityBand, i.Site, i.Department, i.AgeDays, i.EntityLabel, i.EntityGroupLabel, u.*,
                CASE WHEN fv.State IS NULL THEN 'Not read yet' WHEN fv.State = 'Error' THEN 'Error ' || COALESCE(fv.ErrorCode, '') ELSE fv.State END AS FeedState,
                CASE WHEN u.RoomEmail IS NULL OR u.WorkSlots = 0 THEN 0 WHEN MIN(u.DaysWithData, COALESCE(i.AgeDays, u.DaysWithData)) >= st.UtilMinDays AND COALESCE(i.AgeDays, st.JudgeMinDays) >= st.JudgeMinDays THEN 1 ELSE 0 END AS Judged,
                CASE WHEN u.RoomEmail IS NULL THEN 0 ELSE MAX(0, MIN(u.DaysWithData, COALESCE(i.AgeDays, u.DaysWithData))) END AS ObservedDays,
                CASE WHEN u.WorkSlots > 0 THEN ROUND(100.0 * u.BusySlots / u.WorkSlots, 1) END AS BookedPercent
         FROM Room_Inventory i CROSS JOIN st LEFT JOIN u ON u.RoomEmail = i.PrimarySmtpAddress COLLATE NOCASE LEFT JOIN fv ON fv.K = lower(trim(i.PrimarySmtpAddress))
         WHERE i.Kind = 'Room'),
     s AS (
         SELECT r.*, CASE WHEN r.RoomEmail IS NULL OR r.WorkSlots = 0 THEN 'No data' WHEN r.Judged = 0 THEN 'Too little data' WHEN r.BusyAllSlots = 0 THEN 'Never booked' ELSE 'Booked' END AS UtilStatus
         FROM r)
SELECT s.RoomKey, s.UserPrincipalName, s.DisplayName, s.Building, s.City, s.Country, s.Capacity, s.Department,
       COALESCE(s.DaysWithData, 0) AS DaysWithData, COALESCE(s.WorkDays, 0) AS WorkDays, COALESCE(s.WorkSlots, 0) AS WorkSlots, COALESCE(s.BusySlots, 0) AS BusySlots,
       COALESCE(s.TentativeSlots, 0) AS TentativeSlots, COALESCE(s.BusyAllSlots, 0) - COALESCE(s.BusySlots, 0) AS BusyOutsideSlots,
       s.UtilStatus, s.FeedState, s.BookedPercent,
       CASE WHEN s.WorkDays > 0 THEN ROUND(1.0 * s.BusySlots * s.Iv / 60 / s.WorkDays, 1) END AS BusyHoursPerWorkday,
       CASE WHEN s.UtilStatus IN ('No data', 'Too little data', 'Never booked') THEN s.UtilStatus
            WHEN s.BookedPercent < st.LowBelowPercent THEN 'Low' WHEN s.BookedPercent < st.HighFromPercent THEN 'Medium' ELSE 'High' END AS Band,
       s.LastBooked AS LastBookedDay, CASE WHEN s.LastBooked IS NOT NULL AND dd.ScheduleDate IS NOT NULL THEN CAST(julianday(dd.ScheduleDate) - julianday(s.LastBooked) AS INTEGER) END AS DaysSinceBooked,
       s.FirstDay AS WindowFirstDay, s.LastDay AS WindowLastDay, COALESCE(s.DefaultZoneDays, 0) AS DefaultZoneDays, s.Zone AS WorkTimeZone,
       -- added with the rooms report 2.0
       COALESCE(s.DaysWithData, 0) AS WindowDays, ROUND(1.0 * COALESCE(s.BusySlots, 0) * COALESCE(s.Iv, 30) / 60, 1) AS BookedHours, s.ObservedDays, s.Judged,
       COALESCE(s.WeekSource, 'No data') AS WeekSource,
       CASE WHEN s.WeekMask IS NULL THEN NULL ELSE rtrim(CASE substr(s.WeekMask, 1, 1) WHEN '1' THEN 'Mon,' ELSE '' END || CASE substr(s.WeekMask, 2, 1) WHEN '1' THEN 'Tue,' ELSE '' END || CASE substr(s.WeekMask, 3, 1) WHEN '1' THEN 'Wed,' ELSE '' END
            || CASE substr(s.WeekMask, 4, 1) WHEN '1' THEN 'Thu,' ELSE '' END || CASE substr(s.WeekMask, 5, 1) WHEN '1' THEN 'Fri,' ELSE '' END || CASE substr(s.WeekMask, 6, 1) WHEN '1' THEN 'Sat,' ELSE '' END
            || CASE substr(s.WeekMask, 7, 1) WHEN '1' THEN 'Sun,' ELSE '' END, ',') END AS WeekDays,
       CASE WHEN s.WeekStartMin IS NOT NULL THEN printf('%02d:%02d', s.WeekStartMin / 60, s.WeekStartMin % 60) END AS WorkStart, CASE WHEN s.WeekEndMin IS NOT NULL THEN printf('%02d:%02d', s.WeekEndMin / 60, s.WeekEndMin % 60) END AS WorkEnd,
       CASE WHEN s.RoomEmail IS NOT NULL AND s.WorkSlots > 0 AND (s.WeekSource = 'default week' OR s.DefaultZoneDays > 0) THEN 1 ELSE 0 END AS WeekUnknown,
       CASE WHEN s.Judged = 1 AND s.BusyAllSlots = 0 AND s.ObservedDays >= st.UnusedDays THEN 1 ELSE 0 END AS UnusedFlag,
       CASE WHEN s.Judged = 1 AND s.BusyAllSlots = 0 AND s.ObservedDays < st.UnusedDays THEN 1 ELSE 0 END AS NeverFlag,
       s.CapacityBand, s.Site, s.EntityLabel, s.EntityGroupLabel, s.AgeDays,
       CASE s.UtilStatus WHEN 'No data' THEN 'No free/busy data for this room'
            WHEN 'Too little data' THEN 'Too little data: ' || s.ObservedDays || ' days observed, ' || st.JudgeMinDays || ' needed (window ' || s.DaysWithData || ' days)'
            WHEN 'Never booked' THEN 'Never booked in the window of ' || s.DaysWithData || ' days'
            ELSE 'Booked ' || s.BookedPercent || ' percent of working hours over ' || s.DaysWithData || ' days' END AS Statement
FROM s CROSS JOIN st CROSS JOIN dd;

-- Free/busy over the room estate, one row per day of the window: rooms with data, working slots, busy slots and the booked percent of the working days
-- (empty for a day that is not a working day). BusyOutsideSlots = busy slots outside working hours that day.
DROP VIEW IF EXISTS Room_UsageByDay;
CREATE VIEW Room_UsageByDay AS
WITH d AS MATERIALIZED (SELECT Day, WeekdayName, WorkSlots, BusySlots, TentativeSlots, BusySlotsDay, IntervalMinutes FROM Room_DayUsage)
SELECT Day, MIN(WeekdayName) AS WeekdayName, COUNT(*) AS Rooms, SUM(WorkSlots) AS WorkSlots, SUM(BusySlots) AS BusySlots, SUM(TentativeSlots) AS TentativeSlots,
       SUM(BusySlotsDay) - SUM(BusySlots) AS BusyOutsideSlots, MAX(IntervalMinutes) AS IntervalMinutes,
       CASE WHEN SUM(WorkSlots) > 0 THEN ROUND(100.0 * SUM(BusySlots) / SUM(WorkSlots), 1) END AS BookedPercent
FROM d GROUP BY Day;

-- The same by weekday (1 Monday to 7 Sunday) over the window: days, room-days, booked percent of working hours (empty for a day that is not a working day), busy slots
-- outside working hours.
DROP VIEW IF EXISTS Room_UsageByWeekday;
CREATE VIEW Room_UsageByWeekday AS
WITH d AS MATERIALIZED (SELECT Day, Weekday, WeekdayName, WorkSlots, BusySlots, BusySlotsDay FROM Room_DayUsage)
SELECT Weekday, MIN(WeekdayName) AS WeekdayName, COUNT(DISTINCT Day) AS Days, COUNT(*) AS RoomDays, SUM(WorkSlots) AS WorkSlots, SUM(BusySlots) AS BusySlots,
       SUM(BusySlotsDay) - SUM(BusySlots) AS BusyOutsideSlots,
       CASE WHEN SUM(WorkSlots) > 0 THEN ROUND(100.0 * SUM(BusySlots) / SUM(WorkSlots), 1) END AS BookedPercent
FROM d GROUP BY Weekday;

-- The same by building (the Places building of the room; 'No building' when it has none): rooms, rooms with data, never booked, booked percent of working hours, and the window in days.
DROP VIEW IF EXISTS Room_UsageByBuilding;
CREATE VIEW Room_UsageByBuilding AS
SELECT COALESCE(Building, 'No building') AS Building, COUNT(*) AS Rooms, SUM(CASE WHEN UtilStatus NOT IN ('No data', 'Too little data') THEN 1 ELSE 0 END) AS RoomsWithData,
       SUM(CASE WHEN UtilStatus = 'Never booked' THEN 1 ELSE 0 END) AS NeverBooked, SUM(WorkSlots) AS WorkSlots, SUM(BusySlots) AS BusySlots,
       CASE WHEN SUM(WorkSlots) > 0 THEN ROUND(100.0 * SUM(BusySlots) / SUM(WorkSlots), 1) END AS BookedPercent, MAX(WindowDays) AS WindowDays
FROM Room_Utilisation GROUP BY COALESCE(Building, 'No building');

-- The same by capacity band (Small up to CapacitySmallMax seats, Medium up to CapacityMediumMax, Large above, No capacity): rooms, rooms with data, never booked, booked percent of working hours, window in days.
DROP VIEW IF EXISTS Room_UsageByBand;
CREATE VIEW Room_UsageByBand AS
SELECT CapacityBand, COUNT(*) AS Rooms, SUM(CASE WHEN UtilStatus NOT IN ('No data', 'Too little data') THEN 1 ELSE 0 END) AS RoomsWithData,
       SUM(CASE WHEN UtilStatus = 'Never booked' THEN 1 ELSE 0 END) AS NeverBooked, SUM(WorkSlots) AS WorkSlots, SUM(BusySlots) AS BusySlots,
       CASE WHEN SUM(WorkSlots) > 0 THEN ROUND(100.0 * SUM(BusySlots) / SUM(WorkSlots), 1) END AS BookedPercent, MAX(WindowDays) AS WindowDays
FROM Room_Utilisation GROUP BY CapacityBand;

-- Demand by site, weekday and half hour (local time of the room, from its fixed offset), over the free/busy window: how many of the rooms of the site are busy at the same moment.
-- Two steps: first per site, UTC day and slot the rooms with data and the rooms busy; then per weekday and local slot the average share (BusyPercentAvg), the highest share on any day (BusyPercentPeak),
-- and the days on which at least DemandFullPercent of the rooms were busy together (FullDays). A site is the Places building, else the city, else 'No site'. Rooms only.
-- RoomsWithData is the most rooms the site had with data in any of those moments; WindowDays the days of data.
DROP VIEW IF EXISTS Room_DemandSlot;
CREATE VIEW Room_DemandSlot AS
WITH RECURSIVE sl(s) AS (SELECT 0 UNION ALL SELECT s + 1 FROM sl WHERE s < 47),
     fp AS MATERIALIZED (SELECT DemandFullPercent AS P FROM Room_Setting),
     rm AS MATERIALIZED (SELECT lower(trim(PrimarySmtpAddress)) AS K, COALESCE(Site, 'No site') AS Site FROM Room_Inventory WHERE Kind = 'Room' AND PrimarySmtpAddress IS NOT NULL),
     x AS MATERIALIZED (
         SELECT rm.Site AS Site, d.Day AS Day, sl.s AS S, COUNT(*) AS Rooms, SUM(CASE WHEN substr(d.DaySlots, sl.s + 1, 1) = '2' THEN 1 ELSE 0 END) AS Busy, MIN(d.OffsetMinutes) AS Off, MAX(d.IntervalMinutes) AS Iv
         FROM Room_DayUsage d JOIN rm ON rm.K = d.RoomEmail JOIN sl ON sl.s < 1440 / d.IntervalMinutes
         WHERE d.IntervalMinutes = 30 GROUP BY rm.Site, d.Day, sl.s),
     y AS MATERIALIZED (
         SELECT Site, Day, Rooms, Busy, Iv, 100.0 * Busy / Rooms AS Pct, (S * Iv + Off + 1440 * 7) % 1440 AS LocalMin,
                ((CAST(strftime('%w', Day) AS INTEGER) + 6) % 7 + ((S * Iv + Off + 1440 * 7) / 1440 - 7) + 7) % 7 + 1 AS Weekday
         FROM x)
SELECT y.Site, y.Weekday, CASE y.Weekday WHEN 1 THEN 'Mon' WHEN 2 THEN 'Tue' WHEN 3 THEN 'Wed' WHEN 4 THEN 'Thu' WHEN 5 THEN 'Fri' WHEN 6 THEN 'Sat' ELSE 'Sun' END AS WeekdayName,
       y.LocalMin AS SlotStartMin, printf('%02d:%02d', y.LocalMin / 60, y.LocalMin % 60) AS SlotStart, MAX(y.Iv) AS IntervalMinutes,
       COUNT(DISTINCT y.Day) AS Days, MAX(y.Rooms) AS RoomsWithData, ROUND(100.0 * SUM(y.Busy) / SUM(y.Rooms), 1) AS BusyPercentAvg, ROUND(MAX(y.Pct), 1) AS BusyPercentPeak,
       SUM(CASE WHEN y.Pct >= (SELECT P FROM fp) THEN 1 ELSE 0 END) AS FullDays
FROM y GROUP BY y.Site, y.Weekday, y.LocalMin;

-- Peak demand per site: rooms with data, the highest share of its rooms busy at once on any day (PeakBusyPercent) and when (PeakWeekdayName, PeakSlotStart), and the hours a week
-- in which at least DemandFullPercent of its rooms were busy together (FullHoursPerWeek: the half hours of the window that were full, per week of the window). A peak figure needs
-- SiteMinRooms rooms with data: below that the figures are empty and State says so. WindowDays is the window the figures are over.
DROP VIEW IF EXISTS Room_DemandSite;
CREATE VIEW Room_DemandSite AS
WITH s AS MATERIALIZED (SELECT SiteMinRooms FROM Room_Setting),
     u AS MATERIALIZED (SELECT COALESCE(Site, 'No site') AS Site, COUNT(*) AS Rooms, SUM(CASE WHEN UtilStatus <> 'No data' THEN 1 ELSE 0 END) AS RoomsWithData, MAX(WindowDays) AS WindowDays
                        FROM Room_Utilisation GROUP BY COALESCE(Site, 'No site')),
     p AS MATERIALIZED (SELECT Site, Weekday, WeekdayName, SlotStart, BusyPercentPeak, FullDays, IntervalMinutes,
                               ROW_NUMBER() OVER (PARTITION BY Site ORDER BY BusyPercentPeak DESC, BusyPercentAvg DESC, Weekday, SlotStartMin) AS Rn FROM Room_DemandSlot),
     f AS MATERIALIZED (SELECT Site, SUM(FullDays * IntervalMinutes) / 60.0 AS FullHours FROM Room_DemandSlot GROUP BY Site)
SELECT u.Site, u.Rooms, u.RoomsWithData, u.WindowDays,
       CASE WHEN u.RoomsWithData >= s.SiteMinRooms THEN p.BusyPercentPeak END AS PeakBusyPercent,
       CASE WHEN u.RoomsWithData >= s.SiteMinRooms THEN p.WeekdayName END AS PeakWeekdayName, CASE WHEN u.RoomsWithData >= s.SiteMinRooms THEN p.SlotStart END AS PeakSlotStart,
       CASE WHEN u.RoomsWithData >= s.SiteMinRooms AND u.WindowDays > 0 THEN ROUND(f.FullHours / (u.WindowDays / 7.0), 1) END AS FullHoursPerWeek,
       CASE WHEN u.RoomsWithData = 0 THEN 'No free/busy data for this site'
            WHEN u.RoomsWithData < s.SiteMinRooms THEN 'Needs at least ' || s.SiteMinRooms || ' rooms with data (' || u.RoomsWithData || ' here)'
            ELSE 'Over ' || u.WindowDays || ' days' END AS State
FROM u CROSS JOIN s LEFT JOIN p ON p.Site = u.Site AND p.Rn = 1 LEFT JOIN f ON f.Site = u.Site;

-- Possible duplicates: two rooms of the same site (Places building, else city) and floor whose names are near-identical and carry the same digits. Names are compared as lower-case letters without
-- spaces, digits and punctuation, by the share of two-letter pieces they have in common (Dice, as a percent) against DuplicateNameSimilarity (85). The digits must be equal, so "Room 101" and "Room 102" are not
-- a pair. Certainty is always Check first: a possible duplicate is a candidate for a person to look at, never certain and never merged. One row per pair, keys in order.
DROP VIEW IF EXISTS Room_Duplicate;
CREATE VIEW Room_Duplicate AS
WITH RECURSIVE nums(i) AS (SELECT 1 UNION ALL SELECT i + 1 FROM nums WHERE i < 80),
     st AS MATERIALIZED (SELECT DuplicateNameSimilarity AS Pct FROM Room_Setting),
     g AS MATERIALIZED (
         SELECT g.RoomKey, g.DisplayName, g.Site, g.Floor, g.Capacity, lower(g.Site) || '|' || lower(COALESCE(g.Floor, '')) AS Grp, replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(lower(g.DisplayName), '0', ''), '1', ''), '2', ''), '3', ''), '4', ''), '5', ''), '6', ''), '7', ''), '8', ''), '9', ''), ' ', ''), '-', ''), '_', ''), '.', ''), ',', ''), '(', ''), ')', ''), '/', ''), '\', ''), '''', ''), '"', ''), '#', ''), '&', ''), '+', ''), ':', ''), ';', '') AS L, replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(lower(g.DisplayName), 'a', ''), 'b', ''), 'c', ''), 'd', ''), 'e', ''), 'f', ''), 'g', ''), 'h', ''), 'i', ''), 'j', ''), 'k', ''), 'l', ''), 'm', ''), 'n', ''), 'o', ''), 'p', ''), 'q', ''), 'r', ''), 's', ''), 't', ''), 'u', ''), 'v', ''), 'w', ''), 'x', ''), 'y', ''), 'z', ''), ' ', ''), '-', ''), '_', ''), '.', ''), ',', ''), '(', ''), ')', ''), '/', ''), '\', ''), '''', ''), '"', ''), '#', ''), '&', ''), '+', ''), ':', ''), ';', '') AS D
         FROM Room_Inventory g WHERE g.Kind = 'Room' AND g.Site IS NOT NULL AND g.DisplayName IS NOT NULL),
     bg AS MATERIALIZED (SELECT DISTINCT g.RoomKey, g.Grp, substr(g.L, nums.i, 2) AS Bg FROM g JOIN nums ON nums.i < length(g.L)),
     nb AS MATERIALIZED (SELECT RoomKey, COUNT(*) AS N FROM bg GROUP BY RoomKey),
     pr AS MATERIALIZED (SELECT a.RoomKey AS A, b.RoomKey AS B, COUNT(*) AS Sh FROM bg a JOIN bg b ON b.Grp = a.Grp AND b.Bg = a.Bg AND b.RoomKey > a.RoomKey GROUP BY a.RoomKey, b.RoomKey), lg AS MATERIALIZED (SELECT RoomKey, group_concat(DISTINCT SkuPartNumber) AS Parts FROM Room_LicenceSeat GROUP BY RoomKey)
SELECT pr.A AS RoomKeyA, ga.DisplayName AS RoomA, pr.B AS RoomKeyB, gb.DisplayName AS RoomB, ga.Site AS Site, ga.Floor AS Floor,
       CAST(ROUND(200.0 * pr.Sh / (na.N + nbb.N), 0) AS INTEGER) AS SimilarityPercent,
       CASE WHEN ga.Capacity IS NOT NULL AND ga.Capacity = gb.Capacity THEN 1 ELSE 0 END AS SameCapacity, 'Check first' AS Certainty,
       pr.A || '|' || pr.B AS PairKey, ua.BookedPercent AS BusyShareA, ub.BookedPercent AS BusyShareB, la.Parts AS LicenceA, lb.Parts AS LicenceB
FROM pr JOIN g ga ON ga.RoomKey = pr.A JOIN g gb ON gb.RoomKey = pr.B JOIN nb na ON na.RoomKey = pr.A JOIN nb nbb ON nbb.RoomKey = pr.B CROSS JOIN st LEFT JOIN Room_Utilisation ua ON ua.RoomKey = pr.A LEFT JOIN Room_Utilisation ub ON ub.RoomKey = pr.B LEFT JOIN lg la ON la.RoomKey = pr.A LEFT JOIN lg lb ON lb.RoomKey = pr.B
WHERE ga.D = gb.D AND 200.0 * pr.Sh / (na.N + nbb.N) >= st.Pct;

-- One row per room or equipment mailbox: every reason it needs a look, as a separate 0/1 flag, and FlagCount (how many reasons that are switched on in
-- Setup_RoomRule). Rooms with several reasons rank first on every page. A rule switched off gives flag 0 here and no row in Room_Action.
--   Flags     LocCapacity, LocBuilding, LocFloor, LocCity, LocCountry, NoPlaceRecord, NotInRoomList, NameOffPattern (Room_Inventory); NoAutoProcessing, NobodyCanBook, NoApprover,
--             ApproverDisabled, ApproverGone, OnlyDisabledApprovers, ConflictsAllowed, WideWindow, LongDuration, OpenToOutsiders, SubjectOpen, OpenSeries, FullAccessHeld, SendAsHeld (Room_Booking);
--             OversizedLicence, DeadLicence, HiddenLicensed (Room_LicenceSeat, Room_Inventory); NeverBooked, LowUse, LicensedNeverBooked, Unused, WeekUnknown (Room_Utilisation).
--             SubjectOpen is 1 also when the subject is kept and the calendar folder permission feed has landed but not read this room (SubjectUnknown 1: the finding is Unknown, Room_ActionUnknown).
--   Columns   BookingMode, LicenceOutcome (the worst seat outcome of the room: Dead, Oversized, Merely entitled, Justified, Cannot judge; No licence when it holds none) and LicenceOutcomeLabel (Dead is shown as
--             "Dead: cannot be used"), Licences (part numbers), UtilStatus, Band, BookedPercent, WorkSlots and BusySlots, WindowDays (rooms only), and the location and entity values.
DROP VIEW IF EXISTS Room_Cleanup;
CREATE VIEW Room_Cleanup AS
WITH en AS MATERIALIZED (
         SELECT COALESCE(MAX(CASE WHEN Rule = 'LOC-CAPACITY' THEN Enabled END), 1) AS eCapacity,
                COALESCE(MAX(CASE WHEN Rule = 'LOC-BUILDING' THEN Enabled END), 1) AS eBuilding,
                COALESCE(MAX(CASE WHEN Rule = 'LOC-FLOOR' THEN Enabled END), 1) AS eFloor,
                COALESCE(MAX(CASE WHEN Rule = 'LOC-CITY' THEN Enabled END), 1) AS eCity,
                COALESCE(MAX(CASE WHEN Rule = 'LOC-COUNTRY' THEN Enabled END), 1) AS eCountry,
                COALESCE(MAX(CASE WHEN Rule = 'LOC-NOPLACE' THEN Enabled END), 1) AS eNoPlace,
                COALESCE(MAX(CASE WHEN Rule = 'LOC-NOLIST' THEN Enabled END), 1) AS eNoList,
                COALESCE(MAX(CASE WHEN Rule = 'LOC-NAME' THEN Enabled END), 1) AS eName,
                COALESCE(MAX(CASE WHEN Rule = 'BOOK-MANUAL' THEN Enabled END), 1) AS eManual,
                COALESCE(MAX(CASE WHEN Rule = 'BOOK-NOBODY' THEN Enabled END), 1) AS eNobody,
                COALESCE(MAX(CASE WHEN Rule = 'BOOK-NOAPPROVER' THEN Enabled END), 1) AS eNoAppr,
                COALESCE(MAX(CASE WHEN Rule = 'BOOK-APPR-DISABLED' THEN Enabled END), 1) AS eApprDis,
                COALESCE(MAX(CASE WHEN Rule = 'BOOK-APPR-GONE' THEN Enabled END), 1) AS eApprGone,
                COALESCE(MAX(CASE WHEN Rule = 'BOOK-APPR-ONLYDISABLED' THEN Enabled END), 1) AS eOnlyDis,
                COALESCE(MAX(CASE WHEN Rule = 'BOOK-CONFLICTS' THEN Enabled END), 1) AS eConflicts,
                COALESCE(MAX(CASE WHEN Rule = 'BOOK-WINDOW' THEN Enabled END), 1) AS eWindow,
                COALESCE(MAX(CASE WHEN Rule = 'BOOK-DURATION' THEN Enabled END), 1) AS eDuration,
                COALESCE(MAX(CASE WHEN Rule = 'BOOK-OUTSIDERS' THEN Enabled END), 1) AS eOutsiders,
                COALESCE(MAX(CASE WHEN Rule = 'BOOK-SUBJECT' THEN Enabled END), 1) AS eSubject,
                COALESCE(MAX(CASE WHEN Rule = 'BOOK-RECURRING' THEN Enabled END), 1) AS eSeries,
                COALESCE(MAX(CASE WHEN Rule = 'ACC-FULL' THEN Enabled END), 1) AS eFull,
                COALESCE(MAX(CASE WHEN Rule = 'ACC-SENDAS' THEN Enabled END), 1) AS eSendAs,
                COALESCE(MAX(CASE WHEN Rule = 'LIC-OVERSIZED' THEN Enabled END), 1) AS eOversized,
                COALESCE(MAX(CASE WHEN Rule = 'LIC-DEAD' THEN Enabled END), 1) AS eDead,
                COALESCE(MAX(CASE WHEN Rule = 'HIDDEN-LICENSED' THEN Enabled END), 1) AS eHidden,
                COALESCE(MAX(CASE WHEN Rule = 'USE-NEVER' THEN Enabled END), 1) AS eNever,
                COALESCE(MAX(CASE WHEN Rule = 'USE-LOW' THEN Enabled END), 1) AS eLow,
                COALESCE(MAX(CASE WHEN Rule = 'USE-LICENSED-NEVER' THEN Enabled END), 1) AS eLicNever,
                COALESCE(MAX(CASE WHEN Rule = 'USE-UNUSED' THEN Enabled END), 1) AS eUnused,
                COALESCE(MAX(CASE WHEN Rule = 'WEEK-UNKNOWN' THEN Enabled END), 1) AS eWeek
         FROM Room_Rule),
     fl AS MATERIALIZED (SELECT EXISTS (SELECT 1 FROM Exo_FolderPermissionVisit_Current) AS Landed),
     lic AS MATERIALIZED (
         SELECT RoomKey, COUNT(*) AS Seats, SUM(CASE WHEN Outcome = 'Dead' THEN 1 ELSE 0 END) AS Dead, SUM(CASE WHEN Outcome = 'Oversized' THEN 1 ELSE 0 END) AS Oversized,
                MIN(Precedence) AS P, group_concat(SkuPartNumber, ', ') AS Parts,
                group_concat(CASE WHEN Outcome = 'Oversized' THEN SkuPartNumber END, ', ') AS OversizedParts, group_concat(CASE WHEN Outcome = 'Dead' THEN SkuPartNumber END, ', ') AS DeadParts
         FROM Room_LicenceSeat GROUP BY RoomKey),
     bk AS MATERIALIZED (SELECT * FROM Room_Booking),
     ut AS MATERIALIZED (SELECT RoomKey, UtilStatus, Band, BookedPercent, WorkSlots, BusySlots, WindowDays, NeverFlag, UnusedFlag, WeekUnknown, WeekSource FROM Room_Utilisation),
     x AS (
         SELECT i.RoomKey, i.UserPrincipalName, i.DisplayName, i.Kind, i.Building, i.City, i.Country, i.Capacity, i.CapacityBand, i.Site, i.Department, i.EntityLabel, i.EntityGroupLabel,
                b.BookingMode, COALESCE(ut.UtilStatus, 'Not applicable') AS UtilStatus, COALESCE(ut.Band, 'Not applicable') AS Band, ut.BookedPercent, COALESCE(ut.WorkSlots, 0) AS WorkSlots, COALESCE(ut.BusySlots, 0) AS BusySlots,
                ut.WindowDays AS WindowDays,
                CASE WHEN lic.RoomKey IS NULL THEN 'No licence' ELSE CASE lic.P WHEN 1 THEN 'Dead' WHEN 2 THEN 'Oversized' WHEN 3 THEN 'Merely entitled' WHEN 4 THEN 'Justified' ELSE 'Cannot judge' END END AS LicenceOutcome,
                CASE WHEN lic.RoomKey IS NULL THEN 'No licence' ELSE CASE lic.P WHEN 1 THEN 'Dead: cannot be used' WHEN 2 THEN 'Oversized' WHEN 3 THEN 'Merely entitled' WHEN 4 THEN 'Justified' ELSE 'Cannot judge' END END AS LicenceOutcomeLabel,
                lic.Parts AS Licences, lic.OversizedParts AS OversizedParts, lic.DeadParts AS DeadParts, COALESCE(lic.Seats, 0) AS Seats, i.Hidden AS Hidden, COALESCE(ut.WeekSource, 'No data') AS WeekSource,
                COALESCE(b.SubjectUnknown, 0) * fl.Landed * en.eSubject AS SubjectUnknown,
                i.MissingCapacity * en.eCapacity AS LocCapacity, i.MissingBuilding * en.eBuilding AS LocBuilding, i.MissingFloor * en.eFloor AS LocFloor,
                i.MissingCity * en.eCity AS LocCity, i.MissingCountry * en.eCountry AS LocCountry, i.NoPlaceRecord * en.eNoPlace AS NoPlaceRecord, i.NotInRoomList * en.eNoList AS NotInRoomList,
                i.NameOffPattern * en.eName AS NameOffPattern,
                COALESCE(b.NoAutoProcessing, 0) * en.eManual AS NoAutoProcessing, COALESCE(b.NobodyCanBook, 0) * en.eNobody AS NobodyCanBook, COALESCE(b.NoApprover, 0) * en.eNoAppr AS NoApprover,
                COALESCE(b.ApproverDisabled, 0) * en.eApprDis AS ApproverDisabled, COALESCE(b.ApproverGone, 0) * en.eApprGone AS ApproverGone, COALESCE(b.OnlyDisabledApprovers, 0) * en.eOnlyDis AS OnlyDisabledApprovers,
                COALESCE(b.ConflictsAllowed, 0) * en.eConflicts AS ConflictsAllowed,
                COALESCE(b.WideWindow, 0) * en.eWindow AS WideWindow, COALESCE(b.LongDuration, 0) * en.eDuration AS LongDuration,
                COALESCE(b.OpenToOutsiders, 0) * en.eOutsiders AS OpenToOutsiders, MIN(1, COALESCE(b.SubjectOpen, 0) + COALESCE(b.SubjectUnknown, 0) * fl.Landed) * en.eSubject AS SubjectOpen,
                COALESCE(b.OpenSeries, 0) * en.eSeries AS OpenSeries, COALESCE(b.FullAccessFlag, 0) * en.eFull AS FullAccessHeld, COALESCE(b.SendAsFlag, 0) * en.eSendAs AS SendAsHeld,
                CASE WHEN COALESCE(lic.Oversized, 0) > 0 THEN en.eOversized ELSE 0 END AS OversizedLicence, CASE WHEN COALESCE(lic.Dead, 0) > 0 THEN en.eDead ELSE 0 END AS DeadLicence,
                CASE WHEN i.Hidden = 1 AND COALESCE(lic.Seats, 0) > 0 THEN en.eHidden ELSE 0 END AS HiddenLicensed,
                CASE WHEN ut.NeverFlag = 1 THEN en.eNever ELSE 0 END AS NeverBooked, CASE WHEN ut.Band = 'Low' THEN en.eLow ELSE 0 END AS LowUse,
                CASE WHEN ut.UtilStatus = 'Never booked' AND COALESCE(lic.Seats, 0) > 0 THEN en.eLicNever ELSE 0 END AS LicensedNeverBooked,
                CASE WHEN ut.UnusedFlag = 1 THEN en.eUnused ELSE 0 END AS Unused, CASE WHEN ut.WeekUnknown = 1 THEN en.eWeek ELSE 0 END AS WeekUnknown
         FROM Room_Inventory i CROSS JOIN en CROSS JOIN fl
         LEFT JOIN bk b ON b.RoomKey = i.RoomKey LEFT JOIN lic ON lic.RoomKey = i.RoomKey LEFT JOIN ut ON ut.RoomKey = i.RoomKey)
SELECT x.*,
       x.LocCapacity + x.LocBuilding + x.LocFloor + x.LocCity + x.LocCountry + x.NoPlaceRecord + x.NotInRoomList + x.NameOffPattern + x.NoAutoProcessing + x.NobodyCanBook + x.NoApprover
       + x.ApproverDisabled + x.ApproverGone + x.OnlyDisabledApprovers + x.ConflictsAllowed + x.WideWindow + x.LongDuration + x.OpenToOutsiders + x.SubjectOpen + x.OpenSeries + x.FullAccessHeld + x.SendAsHeld
       + x.OversizedLicence + x.DeadLicence + x.HiddenLicensed + x.NeverBooked + x.LowUse + x.LicensedNeverBooked + x.Unused + x.WeekUnknown AS FlagCount,
       ri.AgeDays AS AgeDays
FROM x LEFT JOIN Room_Inventory ri ON ri.RoomKey = x.RoomKey;

-- The findings, one row per finding (the contract of every report pack): Pack, Rule, Priority (1 high, 2 medium, 3 low), ObjectType, ObjectKey, ObjectName,
-- Detail, WhatToDo (one sentence for an administrator). Built from Room_Cleanup (a flag is 1), Room_ListSummary (an empty list), Room_Duplicate (a pair of rooms, ObjectType 'Room pair', the keys joined with |)
-- and the Basic allowance (one finding for the estate), at the effective priority of Room_Rule; a rule switched off in Setup_RoomRule has no rows. ObjectKey is the RoomKey (the lower-cased user principal name),
-- the room list's address or the pair. A rule whose data is not collected (Room_Rule.State) has no rows. Detail names counts, never a person. A signal, not proof: the findings of Use say what the free/busy window shows.
-- One situation is reported once: USE-UNUSED replaces USE-NEVER on a room that has the days for it. USE-LICENSED-NEVER is a second finding of its own (the money) next to USE-NEVER or USE-UNUSED.
-- One pass over the rooms: each room is paired with the rules that are on and kept when the flag of that rule is 1.
DROP VIEW IF EXISTS Room_ActionAll;
CREATE VIEW Room_ActionAll AS
WITH c AS MATERIALIZED (SELECT * FROM Room_Cleanup WHERE FlagCount > 0),
     rl AS MATERIALIZED (SELECT Rule, Priority FROM Room_Rule WHERE Enabled = 1 AND Rule NOT IN ('LIST-EMPTY', 'DUP-CANDIDATE', 'LIC-BASIC') AND Rule NOT IN (SELECT Rule FROM Mgg_RuleState WHERE Pack = 'rooms' AND State = 'Not collected')),
     bk AS MATERIALIZED (SELECT RoomKey, AutomateProcessing, ApproverCount, DisabledApprovers, GoneApprovers, WindowDays, MaxDurationMinutes, FullAccessEntries, SendAsEntries, DefaultCalendarLevel FROM Room_Booking),
     sp AS MATERIALIZED (SELECT NamePattern FROM Room_Setting),
     x AS MATERIALIZED (
         SELECT c.*, rl.Rule AS Rule, rl.Priority AS Priority
         FROM c JOIN rl ON 1 = CASE rl.Rule
              WHEN 'LOC-CAPACITY' THEN c.LocCapacity WHEN 'LOC-BUILDING' THEN c.LocBuilding WHEN 'LOC-FLOOR' THEN c.LocFloor WHEN 'LOC-CITY' THEN c.LocCity WHEN 'LOC-COUNTRY' THEN c.LocCountry
              WHEN 'LOC-NOPLACE' THEN c.NoPlaceRecord WHEN 'LOC-NOLIST' THEN c.NotInRoomList WHEN 'LOC-NAME' THEN c.NameOffPattern WHEN 'BOOK-MANUAL' THEN c.NoAutoProcessing WHEN 'BOOK-NOBODY' THEN c.NobodyCanBook
              WHEN 'BOOK-NOAPPROVER' THEN c.NoApprover WHEN 'BOOK-APPR-DISABLED' THEN c.ApproverDisabled WHEN 'BOOK-APPR-GONE' THEN c.ApproverGone WHEN 'BOOK-APPR-ONLYDISABLED' THEN c.OnlyDisabledApprovers
              WHEN 'BOOK-CONFLICTS' THEN c.ConflictsAllowed WHEN 'BOOK-WINDOW' THEN c.WideWindow WHEN 'BOOK-DURATION' THEN c.LongDuration WHEN 'BOOK-OUTSIDERS' THEN c.OpenToOutsiders
              WHEN 'BOOK-SUBJECT' THEN c.SubjectOpen WHEN 'BOOK-RECURRING' THEN c.OpenSeries WHEN 'ACC-FULL' THEN c.FullAccessHeld WHEN 'ACC-SENDAS' THEN c.SendAsHeld
              WHEN 'LIC-OVERSIZED' THEN c.OversizedLicence WHEN 'LIC-DEAD' THEN c.DeadLicence WHEN 'HIDDEN-LICENSED' THEN c.HiddenLicensed
              WHEN 'USE-NEVER' THEN c.NeverBooked WHEN 'USE-UNUSED' THEN c.Unused WHEN 'USE-LICENSED-NEVER' THEN c.LicensedNeverBooked WHEN 'USE-LOW' THEN c.LowUse WHEN 'WEEK-UNKNOWN' THEN c.WeekUnknown ELSE 0 END)
SELECT 'rooms' AS Pack, x.Rule, x.Priority, x.Kind AS ObjectType, x.RoomKey AS ObjectKey, x.DisplayName AS ObjectName,
       CASE x.Rule
            WHEN 'LOC-CAPACITY' THEN 'No capacity in Places or on the mailbox.' WHEN 'LOC-BUILDING' THEN 'The Places entry has no building.' WHEN 'LOC-FLOOR' THEN 'The Places entry has no floor number or label.'
            WHEN 'LOC-CITY' THEN 'No city in Places or on the room account.' WHEN 'LOC-COUNTRY' THEN 'No country in Places or on the room account.' WHEN 'LOC-NOPLACE' THEN 'The Places directory has no entry for this mailbox.'
            WHEN 'LOC-NOLIST' THEN 'The room is not a member of any room list.'
            WHEN 'LOC-NAME' THEN 'The display name does not match the pattern ' || COALESCE((SELECT NamePattern FROM sp), '') || '.'
            WHEN 'BOOK-MANUAL' THEN 'Automatic processing is ' || COALESCE(bk.AutomateProcessing, 'off') || ': nobody answers booking requests.'
            WHEN 'BOOK-NOBODY' THEN 'Booking mode: ' || COALESCE(x.BookingMode, 'unknown') || '.'
            WHEN 'BOOK-NOAPPROVER' THEN 'Requests are sent to approvers but the room has none.'
            WHEN 'BOOK-APPR-DISABLED' THEN bk.DisabledApprovers || ' of ' || bk.ApproverCount || ' approvers have a disabled account.'
            WHEN 'BOOK-APPR-GONE' THEN bk.GoneApprovers || ' of ' || bk.ApproverCount || ' approvers no longer exist.'
            WHEN 'BOOK-APPR-ONLYDISABLED' THEN 'All ' || bk.ApproverCount || ' approvers are disabled or missing: no request is answered.'
            WHEN 'BOOK-CONFLICTS' THEN 'The room accepts bookings that overlap another one.'
            WHEN 'BOOK-WINDOW' THEN 'People can book ' || bk.WindowDays || ' days ahead.'
            WHEN 'BOOK-DURATION' THEN 'A booking may last ' || bk.MaxDurationMinutes || ' minutes.'
            WHEN 'BOOK-OUTSIDERS' THEN 'Meeting messages from outside the organisation are processed and everyone books without approval.'
            WHEN 'BOOK-SUBJECT' THEN CASE WHEN x.SubjectUnknown = 1 THEN 'The room keeps the subject of bookings; the Default calendar permission has not been read for it yet, so it cannot be judged.'
                                          ELSE 'The room keeps the subject of bookings and the Default calendar permission is ' || COALESCE(bk.DefaultCalendarLevel, 'unknown') || '.' END
            WHEN 'BOOK-RECURRING' THEN 'Recurring meetings are allowed and the scheduling horizon is not enforced: a series may run without an end.'
            WHEN 'ACC-FULL' THEN bk.FullAccessEntries || ' holder(s) have Full Access to the room mailbox.'
            WHEN 'ACC-SENDAS' THEN bk.SendAsEntries || ' holder(s) may send as the room.'
            WHEN 'LIC-OVERSIZED' THEN 'The room account holds a user licence: ' || COALESCE(x.OversizedParts, 'a licence') || '.'
            WHEN 'LIC-DEAD' THEN 'A licence that only works for a signed-in person, on an account that cannot sign in: ' || COALESCE(x.DeadParts, 'a licence') || '.'
            WHEN 'HIDDEN-LICENSED' THEN 'Hidden from the address list and holding ' || x.Seats || ' licence(s).'
            WHEN 'USE-NEVER' THEN 'No booking in the whole free/busy window of ' || COALESCE(x.WindowDays, 0) || ' days.'
            WHEN 'USE-UNUSED' THEN 'No booking in ' || COALESCE(x.WindowDays, 0) || ' days.'
            WHEN 'USE-LICENSED-NEVER' THEN 'The room account holds ' || x.Seats || ' licence(s) and shows no booking in ' || COALESCE(x.WindowDays, 0) || ' days.'
            WHEN 'WEEK-UNKNOWN' THEN 'Working week: ' || x.WeekSource || '; the time zone is not in the time zone table or not stated.'
            ELSE 'Booked ' || COALESCE(x.BookedPercent, 0) || ' percent of working hours over ' || COALESCE(x.WindowDays, 0) || ' days.' END AS Detail,
       CASE x.Rule
            WHEN 'LOC-CAPACITY' THEN 'Set the capacity of the room in the Places directory (or on the mailbox).' WHEN 'LOC-BUILDING' THEN 'Set the building of the room in the Places directory.'
            WHEN 'LOC-FLOOR' THEN 'Set the floor of the room in the Places directory.' WHEN 'LOC-CITY' THEN 'Set the city of the room in the Places directory (or on its account).'
            WHEN 'LOC-COUNTRY' THEN 'Set the country of the room in the Places directory (or on its account).' WHEN 'LOC-NOPLACE' THEN 'Add the room to the Places directory so that its location and capacity can be kept.'
            WHEN 'LOC-NOLIST' THEN 'Add the room to the room list of its building so that people can find it.'
            WHEN 'LOC-NAME' THEN 'Rename the room to the naming convention.'
            WHEN 'BOOK-MANUAL' THEN 'Set the mailbox to accept bookings automatically, or name a person who answers them.'
            WHEN 'BOOK-NOBODY' THEN 'Allow people to book the room, or name approvers who are still there.'
            WHEN 'BOOK-NOAPPROVER' THEN 'Name at least one approver for the room, or let everyone book without approval.'
            WHEN 'BOOK-APPR-DISABLED' THEN 'Replace the approvers whose account is disabled with people who work here.'
            WHEN 'BOOK-APPR-GONE' THEN 'Check the approvers of the room: remove those who no longer exist and name current ones.'
            WHEN 'BOOK-APPR-ONLYDISABLED' THEN 'Name a working approver; until then no request is answered.'
            WHEN 'BOOK-CONFLICTS' THEN 'Switch off conflicts on the room unless double booking is wanted.'
            WHEN 'BOOK-WINDOW' THEN 'Shorten the booking window of the room to what is needed.'
            WHEN 'BOOK-DURATION' THEN 'Set a shorter longest booking for the room.'
            WHEN 'BOOK-OUTSIDERS' THEN 'Switch off processing of outside meeting requests, or require approval.'
            WHEN 'BOOK-SUBJECT' THEN 'Check whether the room should keep the subject of bookings; if not, remove the subject on the room, or limit the Default calendar permission to free/busy.'
            WHEN 'BOOK-RECURRING' THEN 'Require a series to end inside the booking window.'
            WHEN 'ACC-FULL' THEN 'Check who holds Full Access and why; if nobody needs it, remove Full Access and manage the room through calendar delegates.'
            WHEN 'ACC-SENDAS' THEN 'Review the Send As holders and remove those that do not need it.'
            WHEN 'LIC-OVERSIZED' THEN 'Replace the user licence with the room licence if the room has a device, or remove it (or the group that gives it); check first.'
            WHEN 'LIC-DEAD' THEN 'Remove the licence from the account: it is paid in full and does nothing; check first.'
            WHEN 'HIDDEN-LICENSED' THEN 'Check why the room is hidden: if it is in use, show it in the address list; if it is not, remove the licence.'
            WHEN 'USE-NEVER' THEN 'Check whether the room still exists: if not, remove it; if it does, tell people that it can be booked.'
            WHEN 'USE-UNUSED' THEN 'Check whether the room still exists.'
            WHEN 'USE-LICENSED-NEVER' THEN 'Release the licence or find out why nobody books the room.'
            WHEN 'WEEK-UNKNOWN' THEN 'Set the working hours and time zone on the room calendar, list the zone in the time zone table, or give the country a week.'
            ELSE 'Look at whether the room is needed, or share it with another team.' END AS WhatToDo
FROM x LEFT JOIN bk ON bk.RoomKey = x.RoomKey
UNION ALL
SELECT 'rooms', r.Rule, r.Priority, 'Room list', s.ListKey, s.ListName, 'The room list has no member.', 'Add the rooms to this room list; or check whether the list is used, and if it is not, remove it.'
FROM Room_ListSummary s JOIN Room_Rule r ON r.Rule = 'LIST-EMPTY' AND r.Enabled = 1 WHERE s.IsEmpty = 1
UNION ALL
SELECT 'rooms', r.Rule, r.Priority, 'Room pair', d.PairKey, d.RoomA || ' / ' || d.RoomB,
       'Same site and floor, names ' || d.SimilarityPercent || ' percent alike' || CASE WHEN d.SameCapacity = 1 THEN ', same capacity' ELSE '' END || '. Check first: a candidate, never certain.',
       'Check whether both exist; remove one if they are the same room. Rooms are never merged by the report.'
FROM Room_Duplicate d JOIN Room_Rule r ON r.Rule = 'DUP-CANDIDATE' AND r.Enabled = 1
UNION ALL
SELECT 'rooms', r.Rule, r.Priority, 'Tenant', 'rooms-licence-basic', 'Basic room licences',
       b.BasicRooms || ' room(s) hold a Basic licence, the allowance is ' || b.Allowance || ' and ' || b.ProRooms || ' room(s) hold Pro.',
       'Check whether the rooms with Pro need what Pro adds; the report cannot tell.'
FROM (SELECT (SELECT BasicAllowance FROM Room_Setting) AS Allowance, COUNT(DISTINCT CASE WHEN Tier = 'Basic' THEN RoomKey END) AS BasicRooms, COUNT(DISTINCT CASE WHEN Tier = 'Pro' THEN RoomKey END) AS ProRooms FROM Room_Licence) b
JOIN Room_Rule r ON r.Rule = 'LIC-BASIC' AND r.Enabled = 1 WHERE b.Allowance IS NOT NULL AND b.BasicRooms < b.Allowance AND b.ProRooms > 0;

-- The headline numbers of the data as it is now: one row. Each number is the count of a view (tests\Test-RoomReport.ps1 checks that it is):
--   Rooms, Equipment (Room_Inventory by Kind); PlacesLoaded; RoomsInPlaces (rooms with a Places entry); RoomsComplete (all five location fields filled),
--   AvgComplete (average PercentComplete); MissingCapacity, MissingBuilding, MissingFloor, MissingCity, MissingCountry, NoPlaceRecord, NotInRoomList (the flags of
--   Room_Inventory, whatever Setup_RoomRule says); RoomLists, EmptyLists (Room_ListSummary); NameOffPattern, HiddenRooms.
--   BookingRead (rooms and equipment the booking feed has read); AutoAcceptEveryone, ApprovalRequired (modes Approval required and Listed people book, others ask),
--   ListedPeople (mode Auto-accept for listed people), NobodyCanBook, NoAutoProcessing, NoApprover, ApproverDisabled, ApproverGone, OnlyDisabledApprovers, ConflictsAllowed, WideWindow, LongDuration,
--   OpenToOutsiders, SubjectOpen, OpenSeries; AccessFullHeld, AccessDelegatesOnly, AccessNeither, AccessNotRead (Room_Booking.AccessState), SendAsHeld.
--   LicensedRooms (accounts with a licence), RoomLicenceRooms (with a Room licence), then rooms by seat outcome: DeadRooms, OversizedRooms (was ReclaimRooms), MerelyEntitledRooms, JustifiedRooms,
--   CannotJudgeRooms (a room with several seats counts once in each outcome it has); UnmetNeedRows (Room_LicenceNeed).
--   RoomsWithData, TooLittleData, NeverBooked, LowUse, UnusedRooms (rooms by Room_Utilisation status and band; read from Room_Cleanup, so a rule switched off in Setup_RoomRule does not change them: NeverBooked and
--   LowUse count the rooms in the status and the band, not the flags); BookedPercent (all rooms, working hours of the window); WindowDays (the longest free/busy window in days, which every figure above it that
--   depends on the window is over); WeekDefault (rooms whose week is the default week), WeekUnknown; DuplicatePairs (Room_Duplicate).
--   FlaggedRooms (rooms and equipment with FlagCount above 0), Actions, ActionsP1, ActionsP2, ActionsP3 (rows of Room_Action).
--   PriceRowsNoCurrency, PriceRowsNote (last): rows of the price list that have a licence and a number but no currency, so Room_LicencePrice does not use them (0 when none), and the sentence '{n} price row(s) without a currency left out, not used' (empty text when 0).
-- Round 17: a column that counts what a feed read is NULL while that feed has no completed load (cm, from Mgg_PackFreshness), never 0: the figure rests on the mailbox list (M) and on the others named above. Left as numbers: Actions and ActionsP1 to ActionsP3 (findings: a rule that is Not collected gives none), AccessNotRead (a not-read count), PlacesLoaded (a loaded flag), PriceRows* (setup).
DROP VIEW IF EXISTS Room_Counter;
CREATE VIEW Room_Counter AS
WITH cm AS MATERIALIZED (SELECT COALESCE(MAX(CASE WHEN Feed = 'exo-mailboxes' THEN Collected = 'none' END), 1) AS M, COALESCE(MAX(CASE WHEN Feed = 'graph-places' THEN Collected = 'none' END), 1) AS P, COALESCE(MAX(CASE WHEN Feed = 'exo-calendar-processing' THEN Collected = 'none' END), 1) AS C, COALESCE(MAX(CASE WHEN Feed = 'exo-mailbox-permissions' THEN Collected = 'none' END), 1) AS X, COALESCE(MAX(CASE WHEN Feed = 'exo-recipient-permissions' THEN Collected = 'none' END), 1) AS S, COALESCE(MAX(CASE WHEN Feed = 'exo-mailbox-folder-permissions' THEN Collected = 'none' END), 1) AS F, COALESCE(MAX(CASE WHEN Feed = 'graph-users' THEN Collected = 'none' END), 1) AS U, COALESCE(MAX(CASE WHEN Feed = 'graph-licenses' THEN Collected = 'none' END), 1) AS L, COALESCE(MAX(CASE WHEN Feed = 'graph-user-licenses' THEN Collected = 'none' END), 1) AS UL, COALESCE(MAX(CASE WHEN Feed = 'graph-room-schedule' THEN Collected = 'none' END), 1) AS R FROM Mgg_PackFreshness WHERE Pack = 'rooms' AND Feed IS NOT NULL),
     cb AS MATERIALIZED (
WITH i AS MATERIALIZED (
         SELECT SUM(Kind = 'Room') AS Rooms, SUM(Kind = 'Equipment') AS Equipment, MAX(PlacesLoaded) AS PlacesLoaded,
                SUM(Kind = 'Room' AND HasPlace = 1) AS RoomsInPlaces, SUM(Kind = 'Room' AND FieldsFilled = 5) AS RoomsComplete, ROUND(AVG(CASE WHEN Kind = 'Room' THEN PercentComplete END), 1) AS AvgComplete,
                SUM(MissingCapacity) AS MissingCapacity, SUM(MissingBuilding) AS MissingBuilding, SUM(MissingFloor) AS MissingFloor, SUM(MissingCity) AS MissingCity, SUM(MissingCountry) AS MissingCountry,
                SUM(NoPlaceRecord) AS NoPlaceRecord, SUM(NotInRoomList) AS NotInRoomList, SUM(NameOffPattern) AS NameOffPattern, SUM(COALESCE(Hidden, 0)) AS HiddenRooms
         FROM Room_Inventory),
     b AS MATERIALIZED (
         SELECT SUM(BookingRead) AS BookingRead, SUM(BookingMode = 'Auto-accept, everyone') AS AutoAcceptEveryone, SUM(BookingMode = 'Auto-accept for listed people') AS ListedPeople,
                SUM(BookingMode IN ('Approval required', 'Listed people book, others ask')) AS ApprovalRequired, SUM(NobodyCanBook) AS NobodyCanBook, SUM(NoAutoProcessing) AS NoAutoProcessing,
                SUM(NoApprover) AS NoApprover, SUM(ApproverDisabled) AS ApproverDisabled, SUM(ApproverGone) AS ApproverGone, SUM(OnlyDisabledApprovers) AS OnlyDisabledApprovers, SUM(ConflictsAllowed) AS ConflictsAllowed,
                SUM(WideWindow) AS WideWindow, SUM(LongDuration) AS LongDuration, SUM(OpenToOutsiders) AS OpenToOutsiders, SUM(SubjectOpen) AS SubjectOpen, SUM(OpenSeries) AS OpenSeries,
                SUM(AccessState = 'Full access held') AS AccessFullHeld, SUM(AccessState = 'Delegates only') AS AccessDelegatesOnly, SUM(AccessState = 'Neither') AS AccessNeither, SUM(AccessState = 'Not read yet') AS AccessNotRead,
                SUM(SendAsFlag) AS SendAsHeld
         FROM Room_Booking),
     l AS MATERIALIZED (SELECT COUNT(DISTINCT RoomKey) AS Licensed, COUNT(DISTINCT CASE WHEN Class = 'Room licence' THEN RoomKey END) AS RoomLic,
                               COUNT(DISTINCT CASE WHEN Outcome = 'Dead' THEN RoomKey END) AS DeadRooms, COUNT(DISTINCT CASE WHEN Outcome = 'Oversized' THEN RoomKey END) AS OversizedRooms,
                               COUNT(DISTINCT CASE WHEN Outcome = 'Merely entitled' THEN RoomKey END) AS MerelyRooms, COUNT(DISTINCT CASE WHEN Outcome = 'Justified' THEN RoomKey END) AS JustifiedRooms,
                               COUNT(DISTINCT CASE WHEN Outcome = 'Cannot judge' THEN RoomKey END) AS CannotJudgeRooms FROM Room_LicenceSeat),
     s AS MATERIALIZED (SELECT COUNT(*) AS RoomLists, SUM(IsEmpty) AS EmptyLists FROM Room_ListSummary),
     c AS MATERIALIZED (
         SELECT SUM(Kind = 'Room' AND UtilStatus NOT IN ('No data', 'Too little data', 'Not applicable')) AS RoomsWithData, SUM(UtilStatus = 'Too little data') AS TooLittleData, SUM(UtilStatus = 'Never booked') AS NeverBooked, SUM(Band = 'Low') AS LowUse,
                CASE WHEN SUM(WorkSlots) > 0 THEN ROUND(100.0 * SUM(BusySlots) / SUM(WorkSlots), 1) END AS BookedPercent, SUM(FlagCount > 0) AS FlaggedRooms, MAX(WindowDays) AS WindowDays,
                SUM(WeekSource = 'default week') AS WeekDefault,
                SUM(LocCapacity) AS f1, SUM(LocBuilding) AS f2, SUM(LocFloor) AS f3, SUM(LocCity) AS f4, SUM(LocCountry) AS f5, SUM(NoPlaceRecord) AS f6, SUM(NotInRoomList) AS f7, SUM(NoAutoProcessing) AS f8, SUM(NobodyCanBook) AS f9, SUM(NoApprover) AS f10, SUM(ApproverDisabled) AS f11, SUM(ApproverGone) AS f12, SUM(ConflictsAllowed) AS f13, SUM(WideWindow) AS f14, SUM(LongDuration) AS f15, SUM(OversizedLicence) AS f16, SUM(NeverBooked) AS f17, SUM(LowUse) AS f18, SUM(NameOffPattern) AS f19, SUM(OnlyDisabledApprovers) AS f20, SUM(OpenToOutsiders) AS f21, SUM(SubjectOpen) AS f22, SUM(OpenSeries) AS f23, SUM(FullAccessHeld) AS f24, SUM(SendAsHeld) AS f25, SUM(DeadLicence) AS f26, SUM(HiddenLicensed) AS f27, SUM(LicensedNeverBooked) AS f28, SUM(Unused) AS f29, SUM(WeekUnknown) AS f30, SUM(SubjectUnknown) AS f31
         FROM Room_Cleanup),
     n AS MATERIALIZED (
         SELECT 'LOC-CAPACITY' AS Rule, f1 AS N FROM c UNION ALL SELECT 'LOC-BUILDING', f2 FROM c UNION ALL SELECT 'LOC-FLOOR', f3 FROM c UNION ALL SELECT 'LOC-CITY', f4 FROM c UNION ALL SELECT 'LOC-COUNTRY', f5 FROM c
         UNION ALL SELECT 'LOC-NOPLACE', f6 FROM c UNION ALL SELECT 'LOC-NOLIST', f7 FROM c UNION ALL SELECT 'BOOK-MANUAL', f8 FROM c UNION ALL SELECT 'BOOK-NOBODY', f9 FROM c UNION ALL SELECT 'BOOK-NOAPPROVER', f10 FROM c
         UNION ALL SELECT 'BOOK-APPR-DISABLED', f11 FROM c UNION ALL SELECT 'BOOK-APPR-GONE', f12 FROM c UNION ALL SELECT 'BOOK-CONFLICTS', f13 FROM c UNION ALL SELECT 'BOOK-WINDOW', f14 FROM c
         UNION ALL SELECT 'BOOK-DURATION', f15 FROM c UNION ALL SELECT 'LIC-OVERSIZED', f16 FROM c UNION ALL SELECT 'USE-NEVER', f17 FROM c UNION ALL SELECT 'USE-LOW', f18 FROM c
         UNION ALL SELECT 'LOC-NAME', f19 FROM c UNION ALL SELECT 'BOOK-APPR-ONLYDISABLED', f20 FROM c UNION ALL SELECT 'BOOK-OUTSIDERS', f21 FROM c UNION ALL SELECT 'BOOK-SUBJECT', f22 - f31 FROM c
         UNION ALL SELECT 'BOOK-RECURRING', f23 FROM c UNION ALL SELECT 'ACC-FULL', f24 FROM c UNION ALL SELECT 'ACC-SENDAS', f25 FROM c UNION ALL SELECT 'LIC-DEAD', f26 FROM c
         UNION ALL SELECT 'HIDDEN-LICENSED', f27 FROM c UNION ALL SELECT 'USE-LICENSED-NEVER', f28 FROM c UNION ALL SELECT 'USE-UNUSED', f29 FROM c UNION ALL SELECT 'WEEK-UNKNOWN', f30 FROM c
         UNION ALL SELECT 'LIST-EMPTY', COALESCE(EmptyLists, 0) FROM s
         UNION ALL SELECT 'DUP-CANDIDATE', COUNT(*) FROM Room_Duplicate
         UNION ALL SELECT 'LIC-BASIC', COUNT(*) FROM Room_ActionAll WHERE Rule = 'LIC-BASIC'),
     -- the same row test as Room_LicencePrice (a licence, a number), and no currency: kept in step with it
     nc AS MATERIALIZED (SELECT COUNT(*) AS N FROM Setup_LicencePrice
                         WHERE SkuPartNumber IS NOT NULL AND trim(SkuPartNumber) <> '' AND YearlyPrice IS NOT NULL
                           AND trim(YearlyPrice) GLOB '*[0-9]*' AND trim(YearlyPrice) NOT GLOB '*[^0-9.]*'
                           AND length(trim(YearlyPrice)) - length(replace(trim(YearlyPrice), '.', '')) <= 1
                           AND NULLIF(upper(trim(Currency)), '') IS NULL),
     k AS MATERIALIZED (SELECT EXISTS (SELECT 1 FROM Exo_CalendarProcessing_Current) AS Cal, EXISTS (SELECT 1 FROM Exo_MailboxPermissionVisit_Current) AS Mbx, EXISTS (SELECT 1 FROM Exo_RecipientPermission_Current) AS Snd, EXISTS (SELECT 1 FROM Place_Room_Current) AS Plc, EXISTS (SELECT 1 FROM Place_RoomList_Current) AS Lst),
  -- Actions, ActionsP1, ActionsP2, ActionsP3 are the rows of Room_Action by priority: the same list as the open list of the engine (a finding an active exception accepts is not one to do, round 16)
  a AS MATERIALIZED (SELECT COUNT(*) AS Actions, COALESCE(SUM(Priority = 1), 0) AS ActionsP1, COALESCE(SUM(Priority = 2), 0) AS ActionsP2, COALESCE(SUM(Priority = 3), 0) AS ActionsP3 FROM Room_Action)
SELECT COALESCE(i.Rooms, 0) AS Rooms, COALESCE(i.Equipment, 0) AS Equipment, k.Plc AS PlacesLoaded, CASE WHEN k.Plc THEN COALESCE(i.RoomsInPlaces, 0) END AS RoomsInPlaces, CASE WHEN k.Plc THEN COALESCE(i.RoomsComplete, 0) END AS RoomsComplete, i.AvgComplete,
       COALESCE(i.MissingCapacity, 0) AS MissingCapacity, CASE WHEN k.Plc THEN COALESCE(i.MissingBuilding, 0) END AS MissingBuilding, CASE WHEN k.Plc THEN COALESCE(i.MissingFloor, 0) END AS MissingFloor, COALESCE(i.MissingCity, 0) AS MissingCity,
       COALESCE(i.MissingCountry, 0) AS MissingCountry, CASE WHEN k.Plc THEN COALESCE(i.NoPlaceRecord, 0) END AS NoPlaceRecord, CASE WHEN k.Plc THEN COALESCE(i.NotInRoomList, 0) END AS NotInRoomList,
       CASE WHEN k.Lst THEN s.RoomLists END AS RoomLists, CASE WHEN k.Lst THEN COALESCE(s.EmptyLists, 0) END AS EmptyLists,
       COALESCE(b.BookingRead, 0) AS BookingRead, CASE WHEN k.Cal THEN COALESCE(b.AutoAcceptEveryone, 0) END AS AutoAcceptEveryone, CASE WHEN k.Cal THEN COALESCE(b.ListedPeople, 0) END AS ListedPeople, CASE WHEN k.Cal THEN COALESCE(b.ApprovalRequired, 0) END AS ApprovalRequired,
       CASE WHEN k.Cal THEN COALESCE(b.NobodyCanBook, 0) END AS NobodyCanBook, CASE WHEN k.Cal THEN COALESCE(b.NoAutoProcessing, 0) END AS NoAutoProcessing, CASE WHEN k.Cal THEN COALESCE(b.NoApprover, 0) END AS NoApprover, CASE WHEN k.Cal THEN COALESCE(b.ApproverDisabled, 0) END AS ApproverDisabled,
       CASE WHEN k.Cal THEN COALESCE(b.ApproverGone, 0) END AS ApproverGone, CASE WHEN k.Cal THEN COALESCE(b.ConflictsAllowed, 0) END AS ConflictsAllowed, CASE WHEN k.Cal THEN COALESCE(b.WideWindow, 0) END AS WideWindow, CASE WHEN k.Cal THEN COALESCE(b.LongDuration, 0) END AS LongDuration,
       l.Licensed AS LicensedRooms, l.RoomLic AS RoomLicenceRooms, l.OversizedRooms AS OversizedRooms,
       COALESCE(c.RoomsWithData, 0) AS RoomsWithData, COALESCE(c.NeverBooked, 0) AS NeverBooked, COALESCE(c.LowUse, 0) AS LowUse, c.BookedPercent,
       COALESCE(c.FlaggedRooms, 0) AS FlaggedRooms, a.Actions, a.ActionsP1, a.ActionsP2, a.ActionsP3,
       -- added with the rooms report 2.0
       COALESCE(i.NameOffPattern, 0) AS NameOffPattern, COALESCE(i.HiddenRooms, 0) AS HiddenRooms,
       CASE WHEN k.Cal THEN COALESCE(b.OnlyDisabledApprovers, 0) END AS OnlyDisabledApprovers, CASE WHEN k.Cal THEN COALESCE(b.OpenToOutsiders, 0) END AS OpenToOutsiders, CASE WHEN k.Cal THEN COALESCE(b.SubjectOpen, 0) END AS SubjectOpen, CASE WHEN k.Cal THEN COALESCE(b.OpenSeries, 0) END AS OpenSeries,
       CASE WHEN k.Mbx THEN COALESCE(b.AccessFullHeld, 0) END AS AccessFullHeld, CASE WHEN k.Mbx THEN COALESCE(b.AccessDelegatesOnly, 0) END AS AccessDelegatesOnly, CASE WHEN k.Mbx THEN COALESCE(b.AccessNeither, 0) END AS AccessNeither, COALESCE(b.AccessNotRead, 0) AS AccessNotRead,
       CASE WHEN k.Snd THEN COALESCE(b.SendAsHeld, 0) END AS SendAsHeld,
       l.DeadRooms AS DeadRooms, l.MerelyRooms AS MerelyEntitledRooms, l.JustifiedRooms AS JustifiedRooms, l.CannotJudgeRooms AS CannotJudgeRooms, (SELECT COUNT(*) FROM Room_LicenceNeed) AS UnmetNeedRows,
       COALESCE(c.TooLittleData, 0) AS TooLittleData, COALESCE(c.f29, 0) AS UnusedRooms, COALESCE(c.WindowDays, 0) AS WindowDays, COALESCE(c.WeekDefault, 0) AS WeekDefault, COALESCE(c.f30, 0) AS WeekUnknown,
       CASE WHEN k.Plc THEN (SELECT COUNT(*) FROM Room_Duplicate) END AS DuplicatePairs,
       nc.N AS PriceRowsNoCurrency,
       CASE WHEN nc.N > 0 THEN nc.N || CASE WHEN nc.N = 1 THEN ' price row' ELSE ' price rows' END || ' without a currency left out, not used' ELSE '' END AS PriceRowsNote
FROM i CROSS JOIN b CROSS JOIN l CROSS JOIN s CROSS JOIN c CROSS JOIN a CROSS JOIN nc CROSS JOIN k
)
SELECT CASE WHEN cm.M = 1 THEN NULL ELSE cb."Rooms" END AS "Rooms",
       CASE WHEN cm.M = 1 THEN NULL ELSE cb."Equipment" END AS "Equipment",
       cb."PlacesLoaded" AS "PlacesLoaded",
       CASE WHEN cm.M = 1 OR cm.P = 1 THEN NULL ELSE cb."RoomsInPlaces" END AS "RoomsInPlaces",
       CASE WHEN cm.M = 1 OR cm.P = 1 THEN NULL ELSE cb."RoomsComplete" END AS "RoomsComplete",
       CASE WHEN cm.M = 1 OR cm.P = 1 THEN NULL ELSE cb."AvgComplete" END AS "AvgComplete",
       CASE WHEN cm.M = 1 THEN NULL ELSE cb."MissingCapacity" END AS "MissingCapacity",
       CASE WHEN cm.M = 1 OR cm.P = 1 THEN NULL ELSE cb."MissingBuilding" END AS "MissingBuilding",
       CASE WHEN cm.M = 1 OR cm.P = 1 THEN NULL ELSE cb."MissingFloor" END AS "MissingFloor",
       CASE WHEN cm.M = 1 THEN NULL ELSE cb."MissingCity" END AS "MissingCity",
       CASE WHEN cm.M = 1 THEN NULL ELSE cb."MissingCountry" END AS "MissingCountry",
       CASE WHEN cm.M = 1 OR cm.P = 1 THEN NULL ELSE cb."NoPlaceRecord" END AS "NoPlaceRecord",
       CASE WHEN cm.M = 1 OR cm.P = 1 THEN NULL ELSE cb."NotInRoomList" END AS "NotInRoomList",
       CASE WHEN cm.P = 1 THEN NULL ELSE cb."RoomLists" END AS "RoomLists",
       CASE WHEN cm.P = 1 THEN NULL ELSE cb."EmptyLists" END AS "EmptyLists",
       CASE WHEN cm.M = 1 THEN NULL ELSE cb."BookingRead" END AS "BookingRead",
       CASE WHEN cm.M = 1 OR cm.C = 1 THEN NULL ELSE cb."AutoAcceptEveryone" END AS "AutoAcceptEveryone",
       CASE WHEN cm.M = 1 OR cm.C = 1 THEN NULL ELSE cb."ListedPeople" END AS "ListedPeople",
       CASE WHEN cm.M = 1 OR cm.C = 1 THEN NULL ELSE cb."ApprovalRequired" END AS "ApprovalRequired",
       CASE WHEN cm.M = 1 OR cm.C = 1 THEN NULL ELSE cb."NobodyCanBook" END AS "NobodyCanBook",
       CASE WHEN cm.M = 1 OR cm.C = 1 THEN NULL ELSE cb."NoAutoProcessing" END AS "NoAutoProcessing",
       CASE WHEN cm.M = 1 OR cm.C = 1 THEN NULL ELSE cb."NoApprover" END AS "NoApprover",
       CASE WHEN cm.M = 1 OR cm.C = 1 OR cm.U = 1 THEN NULL ELSE cb."ApproverDisabled" END AS "ApproverDisabled",
       CASE WHEN cm.M = 1 OR cm.C = 1 THEN NULL ELSE cb."ApproverGone" END AS "ApproverGone",
       CASE WHEN cm.M = 1 OR cm.C = 1 THEN NULL ELSE cb."ConflictsAllowed" END AS "ConflictsAllowed",
       CASE WHEN cm.M = 1 OR cm.C = 1 THEN NULL ELSE cb."WideWindow" END AS "WideWindow",
       CASE WHEN cm.M = 1 OR cm.C = 1 THEN NULL ELSE cb."LongDuration" END AS "LongDuration",
       CASE WHEN cm.M = 1 OR cm.UL = 1 THEN NULL ELSE cb."LicensedRooms" END AS "LicensedRooms",
       CASE WHEN cm.M = 1 OR cm.L = 1 OR cm.UL = 1 THEN NULL ELSE cb."RoomLicenceRooms" END AS "RoomLicenceRooms",
       CASE WHEN cm.M = 1 OR cm.UL = 1 THEN NULL ELSE cb."OversizedRooms" END AS "OversizedRooms",
       CASE WHEN cm.M = 1 OR cm.R = 1 THEN NULL ELSE cb."RoomsWithData" END AS "RoomsWithData",
       CASE WHEN cm.M = 1 OR cm.R = 1 THEN NULL ELSE cb."NeverBooked" END AS "NeverBooked",
       CASE WHEN cm.M = 1 OR cm.R = 1 THEN NULL ELSE cb."LowUse" END AS "LowUse",
       CASE WHEN cm.M = 1 OR cm.R = 1 THEN NULL ELSE cb."BookedPercent" END AS "BookedPercent",
       CASE WHEN cm.M = 1 THEN NULL ELSE cb."FlaggedRooms" END AS "FlaggedRooms",
       cb."Actions" AS "Actions",
       cb."ActionsP1" AS "ActionsP1",
       cb."ActionsP2" AS "ActionsP2",
       cb."ActionsP3" AS "ActionsP3",
       CASE WHEN cm.M = 1 THEN NULL ELSE cb."NameOffPattern" END AS "NameOffPattern",
       CASE WHEN cm.M = 1 THEN NULL ELSE cb."HiddenRooms" END AS "HiddenRooms",
       CASE WHEN cm.M = 1 OR cm.C = 1 THEN NULL ELSE cb."OnlyDisabledApprovers" END AS "OnlyDisabledApprovers",
       CASE WHEN cm.M = 1 OR cm.C = 1 THEN NULL ELSE cb."OpenToOutsiders" END AS "OpenToOutsiders",
       CASE WHEN cm.M = 1 OR cm.C = 1 OR cm.F = 1 THEN NULL ELSE cb."SubjectOpen" END AS "SubjectOpen",
       CASE WHEN cm.M = 1 OR cm.C = 1 THEN NULL ELSE cb."OpenSeries" END AS "OpenSeries",
       CASE WHEN cm.M = 1 OR cm.X = 1 THEN NULL ELSE cb."AccessFullHeld" END AS "AccessFullHeld",
       CASE WHEN cm.M = 1 OR cm.X = 1 OR cm.F = 1 THEN NULL ELSE cb."AccessDelegatesOnly" END AS "AccessDelegatesOnly",
       CASE WHEN cm.M = 1 OR cm.X = 1 OR cm.F = 1 THEN NULL ELSE cb."AccessNeither" END AS "AccessNeither",
       cb."AccessNotRead" AS "AccessNotRead",
       CASE WHEN cm.M = 1 OR cm.S = 1 THEN NULL ELSE cb."SendAsHeld" END AS "SendAsHeld",
       CASE WHEN cm.M = 1 OR cm.L = 1 OR cm.UL = 1 OR cm.U = 1 THEN NULL ELSE cb."DeadRooms" END AS "DeadRooms",
       CASE WHEN cm.M = 1 OR cm.L = 1 OR cm.UL = 1 OR cm.U = 1 THEN NULL ELSE cb."MerelyEntitledRooms" END AS "MerelyEntitledRooms",
       CASE WHEN cm.M = 1 OR cm.L = 1 OR cm.UL = 1 OR cm.U = 1 THEN NULL ELSE cb."JustifiedRooms" END AS "JustifiedRooms",
       CASE WHEN cm.M = 1 OR cm.L = 1 OR cm.UL = 1 THEN NULL ELSE cb."CannotJudgeRooms" END AS "CannotJudgeRooms",
       CASE WHEN cm.M = 1 THEN NULL ELSE cb."UnmetNeedRows" END AS "UnmetNeedRows",
       CASE WHEN cm.M = 1 OR cm.R = 1 THEN NULL ELSE cb."TooLittleData" END AS "TooLittleData",
       CASE WHEN cm.M = 1 OR cm.R = 1 THEN NULL ELSE cb."UnusedRooms" END AS "UnusedRooms",
       CASE WHEN cm.M = 1 OR cm.R = 1 THEN NULL ELSE cb."WindowDays" END AS "WindowDays",
       CASE WHEN cm.M = 1 OR cm.P = 1 OR cm.R = 1 THEN NULL ELSE cb."WeekDefault" END AS "WeekDefault",
       CASE WHEN cm.M = 1 OR cm.R = 1 THEN NULL ELSE cb."WeekUnknown" END AS "WeekUnknown",
       CASE WHEN cm.M = 1 OR cm.P = 1 THEN NULL ELSE cb."DuplicatePairs" END AS "DuplicatePairs",
       cb."PriceRowsNoCurrency" AS "PriceRowsNoCurrency",
       cb."PriceRowsNote" AS "PriceRowsNote"
FROM cb CROSS JOIN cm;

-- The headline numbers per complete load, to chart history. Long form: one row per load, subject and metric; each is what one load of one feed can give on its own.
--   Subject 'Rooms'        load of exo-mailboxes: Rooms, Equipment
--   Subject 'Places'       load of graph-places: Rooms in directory, Complete location (capacity, building, floor, city and country all filled in the Places entry)
--   Subject 'Room lists'   load of graph-places: Lists
--   Subject 'Free/busy'    load of graph-room-schedule (a visit: a load reads the rooms that were due): Rooms read (rooms whose visit row says Active)
DROP VIEW IF EXISTS Room_CounterHistory;
CREATE VIEW Room_CounterHistory AS
WITH lm AS MATERIALIZED (SELECT LoadId, EndedUtc FROM Load WHERE Feed = 'exo-mailboxes' AND Status = 'Complete'),
     lp AS MATERIALIZED (SELECT LoadId, EndedUtc FROM Load WHERE Feed = 'graph-places' AND Status = 'Complete'),
     ls AS MATERIALIZED (SELECT LoadId, EndedUtc FROM Load WHERE Feed = 'graph-room-schedule' AND Status = 'Complete'),
     mx AS MATERIALIZED (SELECT _LoadId AS LoadId, SUM(CASE WHEN RecipientTypeDetails = 'RoomMailbox' THEN 1 ELSE 0 END) AS Rooms, SUM(CASE WHEN RecipientTypeDetails = 'EquipmentMailbox' THEN 1 ELSE 0 END) AS Equip
                         FROM Exo_Mailbox WHERE RecipientTypeDetails IN ('RoomMailbox', 'EquipmentMailbox') GROUP BY _LoadId),
     px AS MATERIALIZED (SELECT _LoadId AS LoadId, COUNT(*) AS N,
                                SUM(CASE WHEN CAST(Capacity AS INTEGER) > 0 AND NULLIF(trim(Building), '') IS NOT NULL AND (NULLIF(trim(FloorLabel), '') IS NOT NULL OR FloorNumber IS NOT NULL)
                                          AND NULLIF(trim(City), '') IS NOT NULL AND NULLIF(trim(CountryOrRegion), '') IS NOT NULL THEN 1 ELSE 0 END) AS Complete
                         FROM Place_Room GROUP BY _LoadId),
     lx AS MATERIALIZED (SELECT _LoadId AS LoadId, COUNT(*) AS N FROM Place_RoomList GROUP BY _LoadId),
     dx AS MATERIALIZED (SELECT _LoadId AS LoadId, COUNT(DISTINCT RoomEmail) AS N FROM Place_RoomScheduleVisit WHERE State = 'Active' GROUP BY _LoadId)
SELECT lm.LoadId, lm.EndedUtc AS LoadedUtc, 'Rooms' AS Subject, 'Rooms' AS Metric, COALESCE(mx.Rooms, 0) AS Value FROM lm LEFT JOIN mx ON mx.LoadId = lm.LoadId
UNION ALL SELECT lm.LoadId, lm.EndedUtc, 'Rooms', 'Equipment', COALESCE(mx.Equip, 0) FROM lm LEFT JOIN mx ON mx.LoadId = lm.LoadId
UNION ALL SELECT lp.LoadId, lp.EndedUtc, 'Places', 'Rooms in directory', COALESCE(px.N, 0) FROM lp LEFT JOIN px ON px.LoadId = lp.LoadId
UNION ALL SELECT lp.LoadId, lp.EndedUtc, 'Places', 'Complete location', COALESCE(px.Complete, 0) FROM lp LEFT JOIN px ON px.LoadId = lp.LoadId
UNION ALL SELECT lp.LoadId, lp.EndedUtc, 'Room lists', 'Lists', COALESCE(lx.N, 0) FROM lp LEFT JOIN lx ON lx.LoadId = lp.LoadId
UNION ALL SELECT ls.LoadId, ls.EndedUtc, 'Free/busy', 'Rooms read', COALESCE(dx.N, 0) FROM ls LEFT JOIN dx ON dx.LoadId = ls.LoadId;

-- Free/busy per complete load of graph-room-schedule, for the trend of use across loads (the newest 12 loads): rooms read, the window in days, and the share of all half hours of those rooms that were busy
-- (all hours of the day and all days of the week, because a trend over loads compares like with like and does not need the working week of each room). Each load is a window, so successive loads overlap:
-- a change shows a few days late. LoadsKept says how many complete loads exist; with fewer than two there is nothing to compare (Room_TrendState).
DROP VIEW IF EXISTS Room_UtilHistory;
CREATE VIEW Room_UtilHistory AS
WITH ls AS MATERIALIZED (SELECT LoadId, EndedUtc, ROW_NUMBER() OVER (ORDER BY LoadId DESC) AS Rn FROM Load WHERE Feed = 'graph-room-schedule' AND Status = 'Complete'),
     x AS MATERIALIZED (SELECT _LoadId AS LoadId, COUNT(DISTINCT RoomEmail) AS Rooms, MAX(CAST(DayCount AS INTEGER)) AS WindowDays, SUM(length(AvailabilityView)) AS Slots,
                               SUM(length(AvailabilityView) - length(replace(AvailabilityView, '2', ''))) AS Busy
                        FROM Place_RoomSchedule WHERE _LoadId IN (SELECT LoadId FROM ls WHERE Rn <= 12) AND AvailabilityView IS NOT NULL GROUP BY _LoadId)
SELECT ls.LoadId, ls.EndedUtc AS LoadedUtc, COALESCE(x.Rooms, 0) AS Rooms, x.WindowDays AS WindowDays,
       CASE WHEN x.Slots > 0 THEN ROUND(100.0 * x.Busy / x.Slots, 1) END AS BusyAllHoursPercent, (SELECT COUNT(*) FROM ls) AS LoadsKept
FROM ls LEFT JOIN x ON x.LoadId = ls.LoadId WHERE ls.Rn <= 12;

-- What the stored history supports. One row per subject: Loads (complete loads, or days of finding history), State ('Not enough history' below two, else 'Enough'), and a sentence that says what is missing.
--   Free/busy   complete loads of graph-room-schedule (Room_UtilHistory)
--   Rooms       complete loads of exo-mailboxes (Room_CounterHistory)
--   Findings    days on which the findings of the pack were recorded (Mgg_FindingTrend, the findings loop); a trend of open findings needs two.
DROP VIEW IF EXISTS Room_TrendState;
CREATE VIEW Room_TrendState AS
WITH t AS (
    SELECT 'Free/busy' AS Subject, COUNT(*) AS Loads FROM Load WHERE Feed = 'graph-room-schedule' AND Status = 'Complete'
    UNION ALL SELECT 'Rooms', COUNT(*) FROM Load WHERE Feed = 'exo-mailboxes' AND Status = 'Complete'
    UNION ALL SELECT 'Findings', COUNT(DISTINCT Day) FROM Mgg_FindingTrend WHERE Pack = 'rooms')
SELECT Subject, Loads, CASE WHEN Loads < 2 THEN 'Not enough history' ELSE 'Enough' END AS State,
       CASE WHEN Loads < 2 THEN 'Not enough history: ' || Loads || CASE Subject WHEN 'Findings' THEN ' day' ELSE ' complete load' END || CASE WHEN Loads = 1 THEN '' ELSE 's' END || ', a trend needs at least 2.'
            ELSE Loads || CASE Subject WHEN 'Findings' THEN ' days' ELSE ' complete loads' END || ' to compare.' END AS Sentence
FROM t;

-- What changed between the two newest complete loads of each feed. One row per change; Area says which feed.
--   Room       rooms and equipment that appeared or disappeared (exo-mailboxes, two newest complete loads): Change Added or Removed.
--   Location   a Places field of a room that changed (graph-places, two newest complete loads): Field Capacity, Building, FloorNumber, FloorLabel, City, Country, Change Changed.
--   Room list  a room that joined or left a room list (graph-places): Change Joined or Left, Field = the list.
--   Booking    a booking rule that changed (exo-calendar-processing, a visit feed: each room's newest read against its previous read): Field = the setting, Change Changed.
--   Licence    a licence that a room account gained or lost (graph-user-licenses, two newest complete loads): Change Gained or Lost, Field = the part number.
-- Each area uses its own feed's loads (LoadedUtc and PreviousLoadedUtc are the end of those loads); with one complete load there is no earlier one and the area has no rows.
-- RoomKey is the user principal name of the mailbox in lower case, or the address when the room is not a mailbox of the store.
DROP VIEW IF EXISTS Room_Change;
CREATE VIEW Room_Change AS
WITH lm AS MATERIALIZED (SELECT LoadId, EndedUtc, Rn FROM (SELECT LoadId, EndedUtc, ROW_NUMBER() OVER (ORDER BY LoadId DESC) AS Rn, FIRST_VALUE(IsBaseline) OVER (ORDER BY LoadId DESC) AS NewBase FROM Load WHERE Feed = 'exo-mailboxes' AND Status = 'Complete') WHERE NewBase = 0),
     lp AS MATERIALIZED (SELECT LoadId, EndedUtc, Rn FROM (SELECT LoadId, EndedUtc, ROW_NUMBER() OVER (ORDER BY LoadId DESC) AS Rn, FIRST_VALUE(IsBaseline) OVER (ORDER BY LoadId DESC) AS NewBase FROM Load WHERE Feed = 'graph-places' AND Status = 'Complete') WHERE NewBase = 0),
     ll AS MATERIALIZED (SELECT LoadId, EndedUtc, Rn FROM (SELECT LoadId, EndedUtc, ROW_NUMBER() OVER (ORDER BY LoadId DESC) AS Rn, FIRST_VALUE(IsBaseline) OVER (ORDER BY LoadId DESC) AS NewBase FROM Load WHERE Feed = 'graph-user-licenses' AND Status = 'Complete') WHERE NewBase = 0),
     mc AS MATERIALIZED (SELECT (SELECT LoadId FROM lm WHERE Rn = 1) AS N, (SELECT EndedUtc FROM lm WHERE Rn = 1) AS NE, (SELECT LoadId FROM lm WHERE Rn = 2) AS P, (SELECT EndedUtc FROM lm WHERE Rn = 2) AS PE),
     pc AS MATERIALIZED (SELECT (SELECT LoadId FROM lp WHERE Rn = 1) AS N, (SELECT EndedUtc FROM lp WHERE Rn = 1) AS NE, (SELECT LoadId FROM lp WHERE Rn = 2) AS P, (SELECT EndedUtc FROM lp WHERE Rn = 2) AS PE),
     lc AS MATERIALIZED (SELECT (SELECT LoadId FROM ll WHERE Rn = 1) AS N, (SELECT EndedUtc FROM ll WHERE Rn = 1) AS NE, (SELECT LoadId FROM ll WHERE Rn = 2) AS P, (SELECT EndedUtc FROM ll WHERE Rn = 2) AS PE),
     -- rooms and equipment
     mn AS MATERIALIZED (SELECT lower(trim(UserPrincipalName)) AS k, UserPrincipalName AS Upn, DisplayName, RecipientTypeDetails FROM Exo_Mailbox
                         WHERE _LoadId = (SELECT N FROM mc) AND (SELECT P FROM mc) IS NOT NULL AND RecipientTypeDetails IN ('RoomMailbox', 'EquipmentMailbox') AND UserPrincipalName IS NOT NULL),
     mp AS MATERIALIZED (SELECT lower(trim(UserPrincipalName)) AS k, UserPrincipalName AS Upn, DisplayName, RecipientTypeDetails FROM Exo_Mailbox
                         WHERE _LoadId = (SELECT P FROM mc) AND RecipientTypeDetails IN ('RoomMailbox', 'EquipmentMailbox') AND UserPrincipalName IS NOT NULL),
     -- Places fields
     rn AS MATERIALIZED (SELECT lower(trim(EmailAddress)) AS k, CAST(Capacity AS TEXT) AS Capacity, Building, CAST(FloorNumber AS TEXT) AS FloorNumber, FloorLabel, City, CountryOrRegion AS Country
                         FROM Place_Room WHERE _LoadId = (SELECT N FROM pc) AND (SELECT P FROM pc) IS NOT NULL AND EmailAddress IS NOT NULL),
     rp AS MATERIALIZED (SELECT lower(trim(EmailAddress)) AS k, CAST(Capacity AS TEXT) AS Capacity, Building, CAST(FloorNumber AS TEXT) AS FloorNumber, FloorLabel, City, CountryOrRegion AS Country
                         FROM Place_Room WHERE _LoadId = (SELECT P FROM pc) AND EmailAddress IS NOT NULL),
     -- room list membership
     ln AS MATERIALIZED (SELECT lower(trim(RoomListEmail)) || '|' || lower(trim(RoomEmail)) AS k, lower(trim(RoomEmail)) AS Room, COALESCE(RoomListName, RoomListEmail) AS ListName FROM Place_RoomListMember
                         WHERE _LoadId = (SELECT N FROM pc) AND (SELECT P FROM pc) IS NOT NULL AND RoomEmail IS NOT NULL AND RoomListEmail IS NOT NULL),
     lq AS MATERIALIZED (SELECT lower(trim(RoomListEmail)) || '|' || lower(trim(RoomEmail)) AS k, lower(trim(RoomEmail)) AS Room, COALESCE(RoomListName, RoomListEmail) AS ListName FROM Place_RoomListMember
                         WHERE _LoadId = (SELECT P FROM pc) AND RoomEmail IS NOT NULL AND RoomListEmail IS NOT NULL),
     -- booking rules: the newest read of each room against the read before it
     cl AS MATERIALIZED (SELECT LoadId FROM Load WHERE Feed = 'exo-calendar-processing' AND Status = 'Complete'),
     cr AS MATERIALIZED (SELECT lower(trim(Mailbox)) AS k, _LoadId AS LoadId, AutomateProcessing, CAST(AllBookInPolicy AS TEXT) AS AllBookInPolicy, CAST(AllRequestInPolicy AS TEXT) AS AllRequestInPolicy,
                                CAST(AllRequestOutOfPolicy AS TEXT) AS AllRequestOutOfPolicy, CAST(BookingWindowInDays AS TEXT) AS BookingWindowInDays, CAST(MaximumDurationInMinutes AS TEXT) AS MaximumDurationInMinutes,
                                CAST(AllowConflicts AS TEXT) AS AllowConflicts, ResourceDelegates, BookInPolicy, RequestInPolicy,
                                CAST(ProcessExternalMeetingMessages AS TEXT) AS ProcessExternalMeetingMessages, CAST(DeleteSubject AS TEXT) AS DeleteSubject,
                                CAST(EnforceSchedulingHorizon AS TEXT) AS EnforceSchedulingHorizon, CAST(AllowRecurringMeetings AS TEXT) AS AllowRecurringMeetings,
                                ROW_NUMBER() OVER (PARTITION BY lower(trim(Mailbox)) ORDER BY _LoadId DESC) AS Rn
                         FROM Exo_CalendarProcessing WHERE _LoadId IN (SELECT LoadId FROM cl) AND Mailbox IS NOT NULL),
     cn AS MATERIALIZED (SELECT * FROM cr WHERE Rn = 1), cp AS MATERIALIZED (SELECT * FROM cr WHERE Rn = 2),
     bj AS MATERIALIZED (SELECT cn.k, cn.LoadId AS N, cp.LoadId AS P, 'AutomateProcessing' AS Field, cp.AutomateProcessing AS Old, cn.AutomateProcessing AS New FROM cn JOIN cp ON cp.k = cn.k WHERE COALESCE(cn.AutomateProcessing, '') <> COALESCE(cp.AutomateProcessing, '')
                         UNION ALL SELECT cn.k, cn.LoadId, cp.LoadId, 'AllBookInPolicy', cp.AllBookInPolicy, cn.AllBookInPolicy FROM cn JOIN cp ON cp.k = cn.k WHERE COALESCE(cn.AllBookInPolicy, '') <> COALESCE(cp.AllBookInPolicy, '')
                         UNION ALL SELECT cn.k, cn.LoadId, cp.LoadId, 'AllRequestInPolicy', cp.AllRequestInPolicy, cn.AllRequestInPolicy FROM cn JOIN cp ON cp.k = cn.k WHERE COALESCE(cn.AllRequestInPolicy, '') <> COALESCE(cp.AllRequestInPolicy, '')
                         UNION ALL SELECT cn.k, cn.LoadId, cp.LoadId, 'AllRequestOutOfPolicy', cp.AllRequestOutOfPolicy, cn.AllRequestOutOfPolicy FROM cn JOIN cp ON cp.k = cn.k WHERE COALESCE(cn.AllRequestOutOfPolicy, '') <> COALESCE(cp.AllRequestOutOfPolicy, '')
                         UNION ALL SELECT cn.k, cn.LoadId, cp.LoadId, 'BookingWindowInDays', cp.BookingWindowInDays, cn.BookingWindowInDays FROM cn JOIN cp ON cp.k = cn.k WHERE COALESCE(cn.BookingWindowInDays, '') <> COALESCE(cp.BookingWindowInDays, '')
                         UNION ALL SELECT cn.k, cn.LoadId, cp.LoadId, 'MaximumDurationInMinutes', cp.MaximumDurationInMinutes, cn.MaximumDurationInMinutes FROM cn JOIN cp ON cp.k = cn.k WHERE COALESCE(cn.MaximumDurationInMinutes, '') <> COALESCE(cp.MaximumDurationInMinutes, '')
                         UNION ALL SELECT cn.k, cn.LoadId, cp.LoadId, 'AllowConflicts', cp.AllowConflicts, cn.AllowConflicts FROM cn JOIN cp ON cp.k = cn.k WHERE COALESCE(cn.AllowConflicts, '') <> COALESCE(cp.AllowConflicts, '')
                         UNION ALL SELECT cn.k, cn.LoadId, cp.LoadId, 'ResourceDelegates', cp.ResourceDelegates, cn.ResourceDelegates FROM cn JOIN cp ON cp.k = cn.k WHERE COALESCE(cn.ResourceDelegates, '') <> COALESCE(cp.ResourceDelegates, '')
                         UNION ALL SELECT cn.k, cn.LoadId, cp.LoadId, 'BookInPolicy', cp.BookInPolicy, cn.BookInPolicy FROM cn JOIN cp ON cp.k = cn.k WHERE COALESCE(cn.BookInPolicy, '') <> COALESCE(cp.BookInPolicy, '')
                         UNION ALL SELECT cn.k, cn.LoadId, cp.LoadId, 'RequestInPolicy', cp.RequestInPolicy, cn.RequestInPolicy FROM cn JOIN cp ON cp.k = cn.k WHERE COALESCE(cn.RequestInPolicy, '') <> COALESCE(cp.RequestInPolicy, '')
                         UNION ALL SELECT cn.k, cn.LoadId, cp.LoadId, 'ProcessExternalMeetingMessages', cp.ProcessExternalMeetingMessages, cn.ProcessExternalMeetingMessages FROM cn JOIN cp ON cp.k = cn.k WHERE COALESCE(cn.ProcessExternalMeetingMessages, '') <> COALESCE(cp.ProcessExternalMeetingMessages, '')
                         UNION ALL SELECT cn.k, cn.LoadId, cp.LoadId, 'DeleteSubject', cp.DeleteSubject, cn.DeleteSubject FROM cn JOIN cp ON cp.k = cn.k WHERE COALESCE(cn.DeleteSubject, '') <> COALESCE(cp.DeleteSubject, '')
                         UNION ALL SELECT cn.k, cn.LoadId, cp.LoadId, 'EnforceSchedulingHorizon', cp.EnforceSchedulingHorizon, cn.EnforceSchedulingHorizon FROM cn JOIN cp ON cp.k = cn.k WHERE COALESCE(cn.EnforceSchedulingHorizon, '') <> COALESCE(cp.EnforceSchedulingHorizon, '')
                         UNION ALL SELECT cn.k, cn.LoadId, cp.LoadId, 'AllowRecurringMeetings', cp.AllowRecurringMeetings, cn.AllowRecurringMeetings FROM cn JOIN cp ON cp.k = cn.k WHERE COALESCE(cn.AllowRecurringMeetings, '') <> COALESCE(cp.AllowRecurringMeetings, '')),
     -- licences of room accounts
     ro AS MATERIALIZED (SELECT lower(ExternalDirectoryObjectId) AS Oid FROM Exo_Mailbox_Current WHERE RecipientTypeDetails IN ('RoomMailbox', 'EquipmentMailbox') AND ExternalDirectoryObjectId IS NOT NULL),
     sn AS MATERIALIZED (SELECT lower(UserId) || '|' || lower(SkuId) AS k, lower(UserId) AS Oid, lower(SkuId) AS Sku FROM Entra_UserLicense
                         WHERE _LoadId = (SELECT N FROM lc) AND (SELECT P FROM lc) IS NOT NULL AND lower(UserId) IN (SELECT Oid FROM ro)),
     sp AS MATERIALIZED (SELECT lower(UserId) || '|' || lower(SkuId) AS k, lower(UserId) AS Oid, lower(SkuId) AS Sku FROM Entra_UserLicense
                         WHERE _LoadId = (SELECT P FROM lc) AND lower(UserId) IN (SELECT Oid FROM ro)),
     sk AS MATERIALIZED (SELECT lower(skuId) AS Sku, skuPartNumber AS Part FROM Entra_License_Current),
     d AS (
         SELECT mc.NE AS LoadedUtc, mc.PE AS PreviousLoadedUtc, 'Room' AS Area, 'Added' AS Change, mn.k AS Ref, 'upn' AS RefKind, NULL AS Field, NULL AS OldValue, CASE mn.RecipientTypeDetails WHEN 'RoomMailbox' THEN 'Room' WHEN 'EquipmentMailbox' THEN 'Equipment' ELSE mn.RecipientTypeDetails END AS NewValue
         FROM mc CROSS JOIN mn WHERE mn.k NOT IN (SELECT k FROM mp)
         UNION ALL SELECT mc.NE, mc.PE, 'Room', 'Removed', mp.k, 'upn', NULL, CASE mp.RecipientTypeDetails WHEN 'RoomMailbox' THEN 'Room' WHEN 'EquipmentMailbox' THEN 'Equipment' ELSE mp.RecipientTypeDetails END, NULL FROM mc CROSS JOIN mp WHERE mp.k NOT IN (SELECT k FROM mn) AND mc.N IS NOT NULL AND mc.P IS NOT NULL
         UNION ALL SELECT pc.NE, pc.PE, 'Location', 'Changed', rn.k, 'smtp', 'Capacity', rp.Capacity, rn.Capacity FROM pc CROSS JOIN rn JOIN rp ON rp.k = rn.k WHERE COALESCE(rn.Capacity, '') <> COALESCE(rp.Capacity, '')
         UNION ALL SELECT pc.NE, pc.PE, 'Location', 'Changed', rn.k, 'smtp', 'Building', rp.Building, rn.Building FROM pc CROSS JOIN rn JOIN rp ON rp.k = rn.k WHERE COALESCE(rn.Building, '') <> COALESCE(rp.Building, '')
         UNION ALL SELECT pc.NE, pc.PE, 'Location', 'Changed', rn.k, 'smtp', 'FloorNumber', rp.FloorNumber, rn.FloorNumber FROM pc CROSS JOIN rn JOIN rp ON rp.k = rn.k WHERE COALESCE(rn.FloorNumber, '') <> COALESCE(rp.FloorNumber, '')
         UNION ALL SELECT pc.NE, pc.PE, 'Location', 'Changed', rn.k, 'smtp', 'FloorLabel', rp.FloorLabel, rn.FloorLabel FROM pc CROSS JOIN rn JOIN rp ON rp.k = rn.k WHERE COALESCE(rn.FloorLabel, '') <> COALESCE(rp.FloorLabel, '')
         UNION ALL SELECT pc.NE, pc.PE, 'Location', 'Changed', rn.k, 'smtp', 'City', rp.City, rn.City FROM pc CROSS JOIN rn JOIN rp ON rp.k = rn.k WHERE COALESCE(rn.City, '') <> COALESCE(rp.City, '')
         UNION ALL SELECT pc.NE, pc.PE, 'Location', 'Changed', rn.k, 'smtp', 'Country', rp.Country, rn.Country FROM pc CROSS JOIN rn JOIN rp ON rp.k = rn.k WHERE COALESCE(rn.Country, '') <> COALESCE(rp.Country, '')
         UNION ALL SELECT pc.NE, pc.PE, 'Room list', 'Joined', ln.Room, 'smtp', ln.ListName, NULL, NULL FROM pc CROSS JOIN ln WHERE ln.k NOT IN (SELECT k FROM lq)
         UNION ALL SELECT pc.NE, pc.PE, 'Room list', 'Left', lq.Room, 'smtp', lq.ListName, NULL, NULL FROM pc CROSS JOIN lq WHERE lq.k NOT IN (SELECT k FROM ln) AND pc.N IS NOT NULL AND pc.P IS NOT NULL
         UNION ALL SELECT ln2.EndedUtc, lp2.EndedUtc, 'Booking', 'Changed', bj.k, 'upn', bj.Field, bj.Old, bj.New
         FROM bj JOIN Load ln2 ON ln2.LoadId = bj.N JOIN Load lp2 ON lp2.LoadId = bj.P
         UNION ALL SELECT lc.NE, lc.PE, 'Licence', 'Gained', sn.Oid, 'oid', COALESCE(sk.Part, sn.Sku), NULL, NULL FROM lc CROSS JOIN sn LEFT JOIN sk ON sk.Sku = sn.Sku WHERE sn.k NOT IN (SELECT k FROM sp)
         UNION ALL SELECT lc.NE, lc.PE, 'Licence', 'Lost', sp.Oid, 'oid', COALESCE(sk.Part, sp.Sku), NULL, NULL FROM lc CROSS JOIN sp LEFT JOIN sk ON sk.Sku = sp.Sku WHERE sp.k NOT IN (SELECT k FROM sn) AND lc.N IS NOT NULL AND lc.P IS NOT NULL)
SELECT d.LoadedUtc, d.PreviousLoadedUtc, d.Area, d.Change,
       lower(COALESCE(m1.UserPrincipalName, m2.UserPrincipalName, m3.UserPrincipalName, d.Ref)) AS RoomKey,
       COALESCE(m1.DisplayName, m2.DisplayName, m3.DisplayName, d.Ref) AS RoomName, d.Field, d.OldValue, d.NewValue
FROM d
LEFT JOIN Exo_Mailbox_Current m1 ON d.RefKind = 'upn' AND m1.UserPrincipalName = d.Ref COLLATE NOCASE
LEFT JOIN Exo_Mailbox_Current m2 ON d.RefKind = 'smtp' AND m2.PrimarySmtpAddress = d.Ref COLLATE NOCASE
LEFT JOIN Exo_Mailbox_Current m3 ON d.RefKind = 'oid' AND m3.ExternalDirectoryObjectId = d.Ref COLLATE NOCASE;

-- ===== The open list and the findings loop (docs\reports.md, "The findings loop") =====
-- Room_Action is the contract view: the findings that need doing now (the findings Room_ActionUnknown lists are not among them).
-- The observed rules are read from Setup_RoomRule directly, as Room_Rule.Mode has them (its list of rules that start in observe is empty): this keeps the view shallow for the home pack, which reads it through Mgg_Action. Room_ActionAll (above) is every finding of the rules that are evaluated, a rule in observe mode
-- included (Mode 'Observe' in Room_Rule: the value observe in the Enabled column of Setup_RoomRule). This view leaves the observed rules out; the engine reads
-- Room_ActionAll for the history of findings, Mgg_FindingState. The eight columns are the contract's and do not change.
DROP VIEW IF EXISTS Room_Action;
CREATE VIEW Room_Action AS
SELECT a.Pack, a.Rule, a.Priority, a.ObjectType, a.ObjectKey, a.ObjectName, a.Detail, a.WhatToDo, rt.Title AS RuleTitle
FROM Room_ActionAll AS a
LEFT JOIN Room_Rule AS rt ON rt.Rule = a.Rule
WHERE a.Rule NOT IN (SELECT upper(trim(Rule)) FROM Setup_RoomRule WHERE lower(trim(Enabled)) = 'observe')
  AND NOT (a.Rule = 'BOOK-SUBJECT' AND a.ObjectKey IN (SELECT ObjectKey FROM Room_ActionUnknown))
  -- an active exception (Setup_Exception) accepts the finding: not one to do, as in the engine's open list (Mgg_Action); it stays in <Prefix>_ActionAll and in the exception lists (round 16, ask 49); written as a count, not as an anti-join (the rule of this pack's test)
  AND 0 = (SELECT COUNT(*) FROM Mgg_ExceptionActive AS e WHERE e.Pack = a.Pack COLLATE NOCASE AND (e.Rule = '*' OR e.Rule = a.Rule COLLATE NOCASE)
                  AND ((e.Kind = 'ObjectKey' AND e.Value = a.ObjectKey COLLATE NOCASE) OR (e.Kind = 'NamePattern' AND a.ObjectName LIKE e.LikePattern ESCAPE '\')));

-- The findings that could not be judged (the data they need is not read for that object): the optional contract view of the findings loop (docs\reports.md, "Unknown").
-- BOOK-SUBJECT where the room keeps the subject and the calendar folder permission feed has landed but not read this room yet.
DROP VIEW IF EXISTS Room_ActionUnknown;
CREATE VIEW Room_ActionUnknown AS
SELECT a.Rule AS Rule, a.ObjectType AS ObjectType, a.ObjectKey AS ObjectKey
FROM Room_ActionAll a JOIN Room_Cleanup c ON c.RoomKey = a.ObjectKey
WHERE a.Rule = 'BOOK-SUBJECT' AND c.SubjectUnknown = 1;

-- The open findings of the action list with the entity and country of the room, for a list that shows them (Priority, Area, Issue, Room or device, Entity, Country, What to do).
-- Entity is the room account's entity from the entity dimension: its label says "No entity map loaded" when no map or exception is loaded, never a guess. A finding that is not about one room
-- (a room list, a pair of rooms, the estate) has no country and its entity label is 'Tenant-wide'.
DROP VIEW IF EXISTS Room_ActionEntity;
CREATE VIEW Room_ActionEntity AS
SELECT a.Pack, a.Rule, a.Priority, r.Area, r.Title AS Issue, a.ObjectType, a.ObjectKey, a.ObjectName, a.Detail, a.WhatToDo,
       COALESCE(i.EntityLabel, 'Tenant-wide') AS EntityLabel, COALESCE(i.EntityGroupLabel, 'Tenant-wide') AS EntityGroupLabel, i.Country AS Country, i.Site AS Site, a.RuleTitle AS RuleTitle
FROM Room_Action a JOIN Room_Rule r ON r.Rule = a.Rule LEFT JOIN Room_Inventory i ON i.RoomKey = a.ObjectKey;

-- The rooms with an accepted finding, from the engine's exception list (Setup_Exception, "Exceptions" in docs\reports.md) as the findings loop records it (Mgg_FindingState, State Accepted): the rooms
-- a person decided to keep as they are, with the reason, who approved it and the last day it holds. For What if: a room kept on purpose is not a room to take away. Empty while no exception matches a room.
DROP VIEW IF EXISTS Room_Kept;
CREATE VIEW Room_Kept AS
SELECT ObjectKey AS RoomKey, ObjectName AS RoomName, Rule, ExceptionReason AS Reason, ExceptionApprovedBy AS ApprovedBy, ExceptionEndsOn AS EndsOn
FROM Mgg_FindingState WHERE Pack = 'rooms' AND State = 'Accepted' AND ObjectType IN ('Room', 'Equipment');

-- ===== Status, verdict and pack status (the trio every pack carries: docs\reports.md, "Status and verdict views") =====

-- One row: how current the data behind the rooms pack is and whether the customer setup it reads is filled, in the shape of Licence_PackStatus (money). From Mgg_PackFreshness (the feeds of this pack) and Feed_DataFreshness: the time that counts for "data as of" is the END of the newest complete load (Feed_DataFreshness.LastCompleteEndedUtc).
--   OldestCompleteUtc, OldestFeed, NewestCompleteUtc, FeedCount, FeedsNotFresh, FeedsNeverCompleted, DataAsOfSentence   as in Licence_PackStatus (a feed that never completed is counted, named, and never read as fresh)
--   Currencies, MoneyNote, PriceRowsNoCurrency, PriceRowsNote   the currencies of the usable prices and the sentence a page says; NULL currencies and a sentence saying that no money is shown while no usable price exists
--   SetupCount, SetupFilled, HasSetup, SetupNote   the customer setup tables this pack reads that the customer is expected to fill: how many, how many hold a row, 1 when at least one does, and the sentence ('Not set up: ...' names the empty ones; 'No customer setup is needed for this pack.' without any)
--   FeedsPartial (appended)   feeds whose only loads are partial (read in part): not in FeedsNeverCompleted, named in DataAsOfSentence; a topic that rests on one carries the Note 'partial'. FeedCount counts the feeds the pack DECLARES (Mgg_PackFeed), a feed that never ran included; FeedsNeverCompleted counts the ones never attempted, failed, abandoned or only running.
DROP VIEW IF EXISTS Room_PackStatus;
CREATE VIEW Room_PackStatus AS
WITH f AS MATERIALIZED (SELECT p.Feed AS Feed, p.State AS State, ff.LastCompleteEndedUtc AS E, p.Collected AS C
                        FROM Mgg_PackFreshness p LEFT JOIN Feed_DataFreshness ff ON ff.Feed = p.Feed WHERE p.Pack = 'rooms' AND p.Feed IS NOT NULL),
     a AS MATERIALIZED (SELECT COUNT(*) AS N, COALESCE(SUM(CASE WHEN State <> 'Fresh' THEN 1 ELSE 0 END), 0) AS K, MIN(E) AS O, MAX(E) AS W, COUNT(E) AS Done, COALESCE(SUM(CASE WHEN E IS NULL AND C = 'partial' THEN 1 ELSE 0 END), 0) AS Part FROM f),
     o AS MATERIALIZED (SELECT MIN(Feed) AS Feed FROM f WHERE E = (SELECT O FROM a)),
     nv AS MATERIALIZED (SELECT group_concat(Feed, ', ' ORDER BY Feed) AS Names FROM (SELECT Feed FROM f WHERE E IS NULL AND C <> 'partial' ORDER BY Feed LIMIT 3)),
     cu AS MATERIALIZED (SELECT group_concat(C, ', ' ORDER BY C) AS Cur FROM (SELECT DISTINCT Currency AS C FROM Room_LicencePrice WHERE Currency IS NOT NULL AND trim(Currency) <> '')),
     nc AS MATERIALIZED (SELECT (SELECT COUNT(*) FROM Setup_LicencePrice
                         WHERE SkuPartNumber IS NOT NULL AND trim(SkuPartNumber) <> '' AND YearlyPrice IS NOT NULL
                           AND trim(YearlyPrice) GLOB '*[0-9]*' AND trim(YearlyPrice) NOT GLOB '*[^0-9.]*'
                           AND length(trim(YearlyPrice)) - length(replace(trim(YearlyPrice), '.', '')) <= 1
                           AND NULLIF(upper(trim(Currency)), '') IS NULL) AS N),
     st AS MATERIALIZED (SELECT 'RoomTimeZone' AS Name, (SELECT COUNT(*) FROM Setup_RoomTimeZone WHERE NULLIF(trim(TimeZone), '') IS NOT NULL) > 0 AS Filled
                         UNION ALL SELECT 'RoomLicenceClass' AS Name, (SELECT COUNT(*) FROM Setup_RoomLicenceClass WHERE NULLIF(trim(SkuPartNumber), '') IS NOT NULL) > 0 AS Filled
                         UNION ALL SELECT 'RoomCountryWeek' AS Name, (SELECT COUNT(*) FROM Setup_RoomCountryWeek WHERE NULLIF(trim(Country), '') IS NOT NULL) > 0 AS Filled
                         UNION ALL SELECT 'LicencePrice' AS Name, (SELECT COUNT(*) FROM Setup_LicencePrice WHERE NULLIF(trim(SkuPartNumber), '') IS NOT NULL) > 0 AS Filled),
     su AS MATERIALIZED (SELECT COUNT(*) AS N, COALESCE(SUM(Filled), 0) AS F, group_concat(CASE WHEN Filled = 0 THEN Name END, ', ' ORDER BY Name) AS Empty, group_concat(CASE WHEN Filled = 1 THEN Name END, ', ' ORDER BY Name) AS Done FROM st)
SELECT a.O AS OldestCompleteUtc, o.Feed AS OldestFeed, a.W AS NewestCompleteUtc, a.N AS FeedCount, a.K AS FeedsNotFresh, a.N - a.Done - a.Part AS FeedsNeverCompleted,
       CASE WHEN a.N = 0 THEN 'No source is registered for this pack, so nothing has been collected.'
            WHEN a.Done = 0 AND a.Part > 0 THEN 'Nothing has been collected completely yet: ' || a.Part || CASE WHEN a.Part = 1 THEN ' source has' ELSE ' sources have' END || ' been loaded in part only' || CASE WHEN a.N > a.Part THEN ', ' || (a.N - a.Part) || ' never loaded' ELSE '' END || '.'
            WHEN a.Done = 0 THEN 'Nothing has been collected yet: ' || CASE WHEN a.N = 1 THEN 'the only source has' ELSE 'none of the ' || a.N || ' sources has' END || ' completed a load.'
            ELSE CASE WHEN a.N - a.Done - a.Part > 0 THEN (a.N - a.Done - a.Part) || CASE WHEN a.N - a.Done - a.Part = 1 THEN ' source' ELSE ' sources' END || ' never loaded: ' || nv.Names || CASE WHEN a.N - a.Done - a.Part > 3 THEN ' and ' || (a.N - a.Done - a.Part - 3) || ' more' ELSE '' END || '. ' ELSE '' END || CASE WHEN a.Part > 0 THEN a.Part || CASE WHEN a.Part = 1 THEN ' source' ELSE ' sources' END || ' loaded in part only. ' ELSE '' END || CASE WHEN a.N > a.Done THEN 'Oldest loaded source: ' ELSE 'Oldest source: ' END || o.Feed || ', ' || substr(replace(a.O, 'T', ' '), 1, 16) || ' UTC. '
                 || CASE WHEN a.K = 0 THEN CASE WHEN a.N = 1 THEN 'The only source is fresh.' ELSE 'All ' || a.N || ' sources are fresh.' END
                         ELSE a.K || ' of ' || a.N || CASE WHEN a.N = 1 THEN ' source' ELSE ' sources' END || CASE WHEN a.K = 1 THEN ' is' ELSE ' are' END || ' not fresh.' END END AS DataAsOfSentence,
       cu.Cur AS Currencies,
       CASE WHEN cu.Cur IS NULL THEN 'No prices are loaded (the setup table LicencePrice), so no money is shown'
            ELSE 'Money in ' || cu.Cur || ' at price table prices' END
       || CASE WHEN nc.N > 0 THEN '. ' || nc.N || CASE WHEN nc.N = 1 THEN ' price row' ELSE ' price rows' END || ' without a currency left out, not used' ELSE '' END AS MoneyNote,
       nc.N AS PriceRowsNoCurrency,
       CASE WHEN nc.N > 0 THEN nc.N || CASE WHEN nc.N = 1 THEN ' price row' ELSE ' price rows' END || ' without a currency left out, not used' ELSE '' END AS PriceRowsNote,
       su.N AS SetupCount, su.F AS SetupFilled, CASE WHEN su.F > 0 THEN 1 ELSE 0 END AS HasSetup,
       CASE WHEN su.N = 0 THEN 'No customer setup is needed for this pack.'
            WHEN su.F = 0 THEN 'Not set up: ' || su.Empty || '.'
            WHEN su.F = su.N THEN 'Set up: ' || su.Done || '.'
            ELSE 'Set up: ' || su.Done || '. Not set up: ' || su.Empty || '.' END AS SetupNote,
       a.Part AS FeedsPartial
FROM a CROSS JOIN o CROSS JOIN nv CROSS JOIN cu CROSS JOIN nc CROSS JOIN su;
-- One row per topic of the rooms pack in the house shape of Licence_Status: Pack, Topic, Title, Sentence (ready to show), State ('good', 'warn', 'crit' or 'neutral'), Figure (the number the sentence is about; NULL when none), Unit, Ord, Note.
-- Every topic tests the feed or feeds ITS figure comes from, in this order: collected? then set up? then judge. A topic that cannot be judged (not collected, not set up, not comparable yet) is 'neutral' with Figure and Unit both NULL and the reason in the Sentence: never 0, never 'good'.
-- A topic that is only partly collected may keep its Figure when its Sentence says what the figure covers and what is missing; its Note is then 'partial' and its State is never 'good'. Unit is NULL whenever Figure is NULL.
-- Topics, in Ord order: overview, actions, location, booking, approvers, access, licences, use, duplicates, changes, data-age, setup.
-- Counts come from the kept counter and action views of the pack; the data age and the setup sentence from Room_PackStatus (read once). Whole-tenant figures; no filter context exists in a view.
-- A signal is a thing to look at, not proof; no topic names the person who did something.
DROP VIEW IF EXISTS Room_Status;
CREATE VIEW Room_Status AS
WITH c AS MATERIALIZED (SELECT * FROM Room_Counter),
     ac AS MATERIALIZED (SELECT COUNT(*) AS AcN, COALESCE(SUM(CASE WHEN Priority = 1 THEN 1 ELSE 0 END), 0) AS AcP FROM Room_Action),
     ps AS MATERIALIZED (SELECT FeedCount AS PsN, FeedsNotFresh AS PsK, OldestCompleteUtc AS PsO, FeedsNeverCompleted AS PsV, SetupCount AS PsSc, SetupFilled AS PsSf, SetupNote AS PsSn FROM Room_PackStatus),
     pk AS MATERIALIZED (SELECT Feed, Tables, Collected FROM Mgg_PackFreshness WHERE Pack = 'rooms' AND Feed IS NOT NULL),
     cl AS MATERIALIZED (SELECT ',' || COALESCE(group_concat(Tables, ','), '') || ',' AS L FROM (SELECT p.Tables AS Tables FROM pk p WHERE p.Collected = 'complete')),
     fl AS MATERIALIZED (SELECT (instr(L, ',exo_mailbox,') > 0) AS HasRoom, (instr(L, ',place_room,') > 0) AS HasPlace, (instr(L, ',exo_calendarprocessing,') > 0) AS HasCal, (instr(L, ',place_roomschedule,') > 0 OR instr(L, ',place_roomschedulevisit,') > 0) AS HasSched, (instr(L, ',exo_mailboxpermission,') > 0) AS HasAcc, (instr(L, ',entra_userlicense,') > 0) AS HasLic, (instr(L, ',entra_user,') > 0) AS HasUser FROM cl),
     lb AS MATERIALIZED (SELECT d.Feed AS Feed, d.N AS N, l.IsBaseline AS B FROM (SELECT Feed, COUNT(*) AS N, MAX(LoadId) AS Mx FROM "Load" WHERE Status = 'Complete' AND Feed IN ('exo-mailboxes', 'graph-places', 'exo-calendar-processing', 'graph-user-licenses') GROUP BY Feed) d JOIN "Load" l ON l.LoadId = d.Mx),
     ch AS MATERIALIZED (SELECT COALESCE(SUM(Feed = 'exo-mailboxes' AND N >= 2 AND B = 0), 0) AS CmR, COALESCE(SUM(Feed = 'graph-places' AND N >= 2 AND B = 0), 0) AS CmP, COALESCE(SUM(Feed = 'exo-calendar-processing' AND N >= 2 AND B = 0), 0) AS CmC, COALESCE(SUM(Feed = 'graph-user-licenses' AND N >= 2 AND B = 0), 0) AS CmL, (SELECT COUNT(*) FROM Room_Change) AS ChN FROM lb),
     x AS MATERIALIZED (SELECT * FROM c CROSS JOIN ac CROSS JOIN ps CROSS JOIN fl CROSS JOIN ch),
     o AS (VALUES (1), (2), (3), (4), (5), (6), (7), (8), (9), (10), (11), (12)),
     s AS MATERIALIZED (SELECT 'rooms' AS Pack,
       CASE o.column1
         WHEN 1 THEN 'overview'
         WHEN 2 THEN 'actions'
         WHEN 3 THEN 'location'
         WHEN 4 THEN 'booking'
         WHEN 5 THEN 'approvers'
         WHEN 6 THEN 'access'
         WHEN 7 THEN 'licences'
         WHEN 8 THEN 'use'
         WHEN 9 THEN 'duplicates'
         WHEN 10 THEN 'changes'
         WHEN 11 THEN 'data-age'
         WHEN 12 THEN 'setup'
       END AS Topic,
       CASE o.column1
         WHEN 1 THEN 'Rooms'
         WHEN 2 THEN 'Open findings'
         WHEN 3 THEN 'Location'
         WHEN 4 THEN 'Booking'
         WHEN 5 THEN 'Approvers'
         WHEN 6 THEN 'Access to the room mailboxes'
         WHEN 7 THEN 'Licences on rooms'
         WHEN 8 THEN 'Use of rooms'
         WHEN 9 THEN 'Duplicate rooms'
         WHEN 10 THEN 'Changes'
         WHEN 11 THEN 'Data age'
         WHEN 12 THEN 'Customer setup'
       END AS Title,
       CASE o.column1
         WHEN 1 THEN CASE WHEN HasRoom THEN printf('%,d', Rooms) || CASE WHEN Rooms = 1 THEN ' room' ELSE ' rooms' END || ' and ' || printf('%,d', Equipment) || ' equipment ' || CASE WHEN Equipment = 1 THEN 'mailbox' ELSE 'mailboxes' END ELSE 'Rooms not collected' END
         WHEN 2 THEN CASE WHEN HasRoom THEN printf('%,d', AcN) || CASE WHEN AcN = 1 THEN ' open finding' ELSE ' open findings' END || ', ' || printf('%,d', AcP) || ' priority 1' ELSE 'Open findings not collected (the mailbox list is not collected)' END
         WHEN 3 THEN CASE WHEN HasRoom AND HasPlace THEN printf('%,d', RoomsComplete) || ' of ' || printf('%,d', Rooms) || ' rooms have a complete location; ' || printf('%,d', NoPlaceRecord) || ' are not in the Places directory' ELSE CASE WHEN NOT HasRoom THEN 'Location of rooms not collected (the mailbox list is not collected)' ELSE 'Location of rooms not collected (the Places directory is not collected)' END END
         WHEN 4 THEN CASE WHEN HasRoom AND HasCal THEN printf('%,d', NobodyCanBook) || CASE WHEN NobodyCanBook = 1 THEN ' room cannot' ELSE ' rooms cannot' END || ' be booked by anybody, ' || printf('%,d', NoAutoProcessing) || ' do not process requests, ' || printf('%,d', ApprovalRequired) || ' need an approval' ELSE CASE WHEN NOT HasRoom THEN 'Booking not collected (the mailbox list is not collected)' ELSE 'Booking not collected (the calendar processing settings are not collected)' END END
         WHEN 5 THEN CASE WHEN HasRoom AND HasCal AND HasUser THEN printf('%,d', NoApprover) || CASE WHEN NoApprover = 1 THEN ' room has' ELSE ' rooms have' END || ' no approver, ' || printf('%,d', ApproverDisabled) || ' have a disabled approver, ' || printf('%,d', ApproverGone) || ' have an approver that is gone' ELSE CASE WHEN NOT HasRoom THEN 'Approvers not collected (the mailbox list is not collected)' WHEN NOT HasCal THEN 'Approvers not collected (the calendar processing settings are not collected)' ELSE 'Approvers not collected (the user list is not collected)' END END
         WHEN 6 THEN CASE WHEN HasRoom AND HasAcc AND HasCal THEN printf('%,d', AccessFullHeld) || CASE WHEN AccessFullHeld = 1 THEN ' room has' ELSE ' rooms have' END || ' full access held, ' || printf('%,d', SendAsHeld) || ' a Send As entry, ' || printf('%,d', OpenToOutsiders) || ' open to people outside' ELSE CASE WHEN NOT HasRoom THEN 'Access to the room mailboxes not collected (the mailbox list is not collected)' WHEN NOT HasAcc THEN 'Access to the room mailboxes not collected (the mailbox permissions are not collected)' ELSE 'Access to the room mailboxes not collected (the calendar processing settings are not collected)' END END
         WHEN 7 THEN CASE WHEN HasRoom AND HasLic THEN printf('%,d', OversizedRooms) || CASE WHEN OversizedRooms = 1 THEN ' room holds' ELSE ' rooms hold' END || ' a user licence, ' || printf('%,d', DeadRooms) || ' a licence that does nothing there' ELSE CASE WHEN NOT HasRoom THEN 'Licences on rooms not collected (the mailbox list is not collected)' ELSE 'Licences on rooms not collected (the user licences are not collected)' END END
         WHEN 8 THEN CASE WHEN HasRoom AND HasSched THEN CASE WHEN BookedPercent IS NULL THEN 'Booked hours cannot be told' ELSE printf('%.1f', BookedPercent) || '% of the room hours booked in ' || printf('%,d', WindowDays) || ' days' END || '; ' || printf('%,d', NeverBooked) || CASE WHEN NeverBooked = 1 THEN ' room never booked' ELSE ' rooms never booked' END || ', ' || printf('%,d', LowUse) || ' with low use' ELSE CASE WHEN NOT HasRoom THEN 'Use of rooms not collected (the mailbox list is not collected)' ELSE 'Use of rooms not collected (the room schedules are not collected)' END END
         WHEN 9 THEN CASE WHEN HasRoom AND HasPlace THEN printf('%,d', DuplicatePairs) || CASE WHEN DuplicatePairs = 1 THEN ' pair of rooms looks' ELSE ' pairs of rooms look' END || ' like a duplicate' ELSE 'Duplicate rooms not collected' END
         WHEN 10 THEN CASE WHEN CmR + CmP + CmC + CmL > 0 THEN printf('%,d', ChN) || CASE WHEN ChN = 1 THEN ' change' ELSE ' changes' END || ' since the previous load' || CASE WHEN CmR > 0 AND CmP > 0 AND CmC > 0 AND CmL > 0 THEN '' ELSE ', in ' || substr(CASE WHEN CmR > 0 THEN ', rooms' ELSE '' END || CASE WHEN CmP > 0 THEN ', locations' ELSE '' END || CASE WHEN CmC > 0 THEN ', booking rules' ELSE '' END || CASE WHEN CmL > 0 THEN ', licences' ELSE '' END, 3) || '; cannot be compared yet: ' || substr(CASE WHEN CmR > 0 THEN '' ELSE ', rooms' END || CASE WHEN CmP > 0 THEN '' ELSE ', locations' END || CASE WHEN CmC > 0 THEN '' ELSE ', booking rules' END || CASE WHEN CmL > 0 THEN '' ELSE ', licences' END, 3) END ELSE 'Changes cannot be compared yet: they need two loads of the mailbox list, the Places directory, the booking settings or the user licences, and the newest must not be a full reload' END
         WHEN 11 THEN CASE WHEN PsN = 0 THEN 'No source is registered' WHEN PsO IS NULL THEN 'Nothing has been collected yet' WHEN PsK = 0 THEN CASE WHEN PsN = 1 THEN 'The only source is fresh' ELSE 'All ' || PsN || ' sources fresh' END ELSE PsK || ' of ' || PsN || CASE WHEN PsN = 1 THEN ' source' ELSE ' sources' END || ' not fresh' || CASE WHEN PsV > 0 THEN '; ' || PsV || ' never loaded' ELSE '' END END
         WHEN 12 THEN PsSn
       END AS Sentence,
       CASE o.column1
         WHEN 1 THEN CASE WHEN HasRoom THEN 'neutral' ELSE 'neutral' END
         WHEN 2 THEN CASE WHEN HasRoom THEN CASE WHEN AcP > 0 THEN 'crit' WHEN AcN > 0 THEN 'warn' ELSE 'good' END ELSE 'neutral' END
         WHEN 3 THEN CASE WHEN HasRoom AND HasPlace THEN CASE WHEN RoomsComplete < Rooms THEN 'warn' ELSE 'good' END ELSE 'neutral' END
         WHEN 4 THEN CASE WHEN HasRoom AND HasCal THEN CASE WHEN NobodyCanBook > 0 THEN 'crit' WHEN NoAutoProcessing + ConflictsAllowed > 0 THEN 'warn' ELSE 'good' END ELSE 'neutral' END
         WHEN 5 THEN CASE WHEN HasRoom AND HasCal AND HasUser THEN CASE WHEN NoApprover + OnlyDisabledApprovers > 0 THEN 'crit' WHEN ApproverDisabled + ApproverGone > 0 THEN 'warn' ELSE 'good' END ELSE 'neutral' END
         WHEN 6 THEN CASE WHEN HasRoom AND HasAcc AND HasCal THEN CASE WHEN AccessFullHeld + SendAsHeld + OpenToOutsiders > 0 THEN 'warn' ELSE 'good' END ELSE 'neutral' END
         WHEN 7 THEN CASE WHEN HasRoom AND HasLic THEN CASE WHEN OversizedRooms + DeadRooms > 0 THEN 'warn' ELSE 'good' END ELSE 'neutral' END
         WHEN 8 THEN CASE WHEN HasRoom AND HasSched THEN 'neutral' ELSE 'neutral' END
         WHEN 9 THEN 'neutral'
         WHEN 10 THEN CASE WHEN CmR + CmP + CmC + CmL > 0 THEN 'neutral' ELSE 'neutral' END
         WHEN 11 THEN CASE WHEN PsN = 0 OR PsO IS NULL THEN 'neutral' WHEN PsK > 0 OR PsV > 0 THEN 'warn' ELSE 'good' END
         WHEN 12 THEN 'neutral'
       END AS State,
       CASE o.column1
         WHEN 1 THEN CASE WHEN HasRoom THEN Rooms END
         WHEN 2 THEN CASE WHEN HasRoom THEN AcN END
         WHEN 3 THEN CASE WHEN HasRoom AND HasPlace THEN Rooms - RoomsComplete END
         WHEN 4 THEN CASE WHEN HasRoom AND HasCal THEN NobodyCanBook END
         WHEN 5 THEN CASE WHEN HasRoom AND HasCal AND HasUser THEN NoApprover END
         WHEN 6 THEN CASE WHEN HasRoom AND HasAcc AND HasCal THEN AccessFullHeld END
         WHEN 7 THEN CASE WHEN HasRoom AND HasLic THEN OversizedRooms END
         WHEN 8 THEN CASE WHEN HasRoom AND HasSched THEN NeverBooked END
         WHEN 9 THEN CASE WHEN HasRoom AND HasPlace THEN DuplicatePairs END
         WHEN 10 THEN CASE WHEN CmR + CmP + CmC + CmL > 0 THEN ChN END
         WHEN 11 THEN CASE WHEN PsN = 0 OR PsO IS NULL THEN NULL ELSE PsK END
         WHEN 12 THEN CASE WHEN PsSf = 0 THEN NULL ELSE PsSf END
       END AS Figure,
       CASE o.column1
         WHEN 1 THEN CASE WHEN HasRoom THEN CASE WHEN (Rooms) IS NOT NULL THEN 'rooms' END END
         WHEN 2 THEN CASE WHEN HasRoom THEN CASE WHEN (AcN) IS NOT NULL THEN 'findings' END END
         WHEN 3 THEN CASE WHEN HasRoom AND HasPlace THEN CASE WHEN (Rooms - RoomsComplete) IS NOT NULL THEN 'rooms' END END
         WHEN 4 THEN CASE WHEN HasRoom AND HasCal THEN CASE WHEN (NobodyCanBook) IS NOT NULL THEN 'rooms' END END
         WHEN 5 THEN CASE WHEN HasRoom AND HasCal AND HasUser THEN CASE WHEN (NoApprover) IS NOT NULL THEN 'rooms' END END
         WHEN 6 THEN CASE WHEN HasRoom AND HasAcc AND HasCal THEN CASE WHEN (AccessFullHeld) IS NOT NULL THEN 'rooms' END END
         WHEN 7 THEN CASE WHEN HasRoom AND HasLic THEN CASE WHEN (OversizedRooms) IS NOT NULL THEN 'rooms' END END
         WHEN 8 THEN CASE WHEN HasRoom AND HasSched THEN CASE WHEN (NeverBooked) IS NOT NULL THEN 'rooms' END END
         WHEN 9 THEN CASE WHEN HasRoom AND HasPlace THEN CASE WHEN (DuplicatePairs) IS NOT NULL THEN 'pairs' END END
         WHEN 10 THEN CASE WHEN CmR + CmP + CmC + CmL > 0 THEN CASE WHEN (ChN) IS NOT NULL THEN 'changes' END END
         WHEN 11 THEN CASE WHEN (CASE WHEN PsN = 0 OR PsO IS NULL THEN NULL ELSE PsK END) IS NOT NULL THEN 'sources' END
         WHEN 12 THEN CASE WHEN (CASE WHEN PsSf = 0 THEN NULL ELSE PsSf END) IS NOT NULL THEN 'setup tables' END
       END AS Unit,
       o.column1 AS Ord,
       CASE o.column1
         WHEN 1 THEN CASE WHEN HasRoom THEN NULL END
         WHEN 2 THEN CASE WHEN HasRoom THEN 'Signals, not proof.' END
         WHEN 3 THEN CASE WHEN HasRoom AND HasPlace THEN NULL END
         WHEN 4 THEN CASE WHEN HasRoom AND HasCal THEN NULL END
         WHEN 5 THEN CASE WHEN HasRoom AND HasCal AND HasUser THEN NULL END
         WHEN 6 THEN CASE WHEN HasRoom AND HasAcc AND HasCal THEN NULL END
         WHEN 7 THEN CASE WHEN HasRoom AND HasLic THEN NULL END
         WHEN 8 THEN CASE WHEN HasRoom AND HasSched THEN NULL END
         WHEN 9 THEN CASE WHEN HasRoom AND HasPlace THEN NULL END
         WHEN 10 THEN CASE WHEN CmR + CmP + CmC + CmL > 0 THEN CASE WHEN CmR > 0 AND CmP > 0 AND CmC > 0 AND CmL > 0 THEN NULL ELSE 'partial' END END
         WHEN 11 THEN NULL
         WHEN 12 THEN NULL
       END AS Note
FROM x CROSS JOIN o),
     tf(Topic, Feed, IsMain) AS (VALUES ('access', 'exo-recipient-permissions', 0), ('actions', 'exo-calendar-processing', 0), ('actions', 'exo-mailbox-folder-permissions', 0), ('actions', 'exo-mailbox-permissions', 0), ('actions', 'exo-recipient-permissions', 0), ('actions', 'graph-licenses', 0), ('actions', 'graph-places', 0), ('actions', 'graph-room-schedule', 0), ('actions', 'graph-user-licenses', 0), ('actions', 'graph-users', 0), ('licences', 'graph-licenses', 0), ('licences', 'graph-users', 0), ('use', 'graph-places', 0)),
     tm AS MATERIALIZED (SELECT tf.Topic AS Topic,
                                CASE WHEN COALESCE(SUM(tf.IsMain = 1 AND COALESCE(pk.Collected, 'none') = 'none'), 0) > 0 OR COALESCE(SUM(COALESCE(pk.Collected, 'none') = 'none'), 0) = COUNT(*) THEN 1 ELSE 0 END AS MainNone,
                                COALESCE(SUM(COALESCE(pk.Collected, 'none') <> 'complete'), 0) AS Part,
                                group_concat(CASE WHEN COALESCE(pk.Collected, 'none') <> 'complete' THEN lower(substr(COALESCE(w.Title, tf.Feed), 1, 1)) || substr(COALESCE(w.Title, tf.Feed), 2) END, '; ') AS Names
                         FROM tf LEFT JOIN pk ON pk.Feed = tf.Feed LEFT JOIN Mgg_FeedWord AS w ON w.Feed = tf.Feed GROUP BY tf.Topic)
SELECT s.Pack AS Pack, s.Topic AS Topic, s.Title AS Title,
       CASE WHEN tm.MainNone > 0 THEN s.Title || ' not collected (' || tm.Names || ' not read)'
            WHEN (s.Figure = 0 OR s.Sentence IS NULL) AND tm.Part > 0 THEN s.Title || ' not counted in full (' || tm.Names || ' not read)'
            WHEN s.Figure IS NOT NULL AND tm.Part > 0 THEN s.Sentence || ' (not collected: ' || tm.Names || ')'
            ELSE s.Sentence END AS Sentence,
       CASE WHEN tm.MainNone > 0 THEN 'neutral' WHEN tm.Part > 0 AND (s.State = 'good' OR s.State IS NULL OR s.Figure = 0 OR s.Sentence IS NULL) THEN 'neutral' ELSE s.State END AS State,
       CASE WHEN tm.MainNone > 0 OR (s.Figure = 0 AND tm.Part > 0) THEN NULL ELSE s.Figure END AS Figure, CASE WHEN tm.MainNone > 0 OR (s.Figure = 0 AND tm.Part > 0) THEN NULL ELSE s.Unit END AS Unit, s.Ord AS Ord,
       CASE WHEN tm.MainNone > 0 THEN NULL WHEN tm.Part > 0 AND (s.Figure IS NOT NULL OR s.State = 'good' OR s.Sentence IS NULL) THEN 'partial' ELSE s.Note END AS Note
FROM s LEFT JOIN tm ON tm.Topic = s.Topic;
-- The one-sentence verdict of the rooms pack: the first-look row. It names the most urgent topic of Room_Status with its figure (crit first, in the order actions, booking, approvers; then warn, in the order actions, booking, approvers, access, licences, location, data-age); among topics of equal State the open findings (actions) come first; with neither, 'Nothing needs attention first.' (good);
-- when no topic could be judged (nothing collected) it says so (neutral). A topic that rests on data that is not collected or not set up is counted in a closing sentence, never read as fine.
-- Columns: Pack, Verdict ('first-look'), Sentence, State, Ord, Topic (the status topic it comes from), Figure, Unit. Always exactly one row.
DROP VIEW IF EXISTS Room_Verdict;
CREATE VIEW Room_Verdict AS
WITH s AS MATERIALIZED (SELECT Topic, Title, Sentence, State, Figure, Unit,
                               CASE WHEN State = 'crit' AND Topic = 'actions' THEN 1 WHEN State = 'crit' AND Topic = 'booking' THEN 2 WHEN State = 'crit' AND Topic = 'approvers' THEN 3 WHEN State = 'crit' THEN 50 WHEN State = 'warn' AND Topic = 'actions' THEN 101 WHEN State = 'warn' AND Topic = 'booking' THEN 102 WHEN State = 'warn' AND Topic = 'approvers' THEN 103 WHEN State = 'warn' AND Topic = 'access' THEN 104 WHEN State = 'warn' AND Topic = 'licences' THEN 105 WHEN State = 'warn' AND Topic = 'location' THEN 106 WHEN State = 'warn' AND Topic = 'data-age' THEN 107 WHEN State = 'warn' THEN 150 END AS Rk,
                               CASE WHEN Topic <> 'setup' AND (Sentence LIKE '%not collected%' OR Sentence LIKE '%not set up%') THEN 1 ELSE 0 END AS Nc
                        FROM Room_Status),
     b AS MATERIALIZED (SELECT Topic, Title, Sentence, State, Figure, Unit FROM s WHERE Rk IS NOT NULL ORDER BY Rk LIMIT 1),
     k AS MATERIALIZED (SELECT COALESCE(SUM(Nc), 0) AS Nc, COALESCE(SUM(CASE WHEN State = 'good' THEN 1 ELSE 0 END), 0) AS G FROM s)
SELECT 'rooms' AS Pack, 'first-look' AS Verdict,
       CASE WHEN b.Topic IS NOT NULL THEN CASE b.State WHEN 'crit' THEN 'Most urgent: ' ELSE 'Next to look at: ' END || b.Sentence 
            WHEN k.G > 0 THEN 'Nothing needs attention first.'
            ELSE 'Nothing can be judged yet.' END
       || CASE WHEN k.Nc > 0 THEN ' ' || k.Nc || CASE WHEN k.Nc = 1 THEN ' topic rests' ELSE ' topics rest' END || ' on data that is not collected or not set up.' ELSE '' END AS Sentence,
       CASE WHEN b.Topic IS NOT NULL THEN b.State WHEN k.G > 0 THEN 'good' ELSE 'neutral' END AS State, 1 AS Ord,
       b.Topic AS Topic, b.Figure AS Figure, b.Unit AS Unit
FROM k LEFT JOIN b ON 1;

-- One row per licence held by room accounts: the part number, its class and tier, how many rooms and seats, the seats per outcome (the vocabulary of Room_LicenceSeat), the price in force and its currency.
--   Seats = Dead + Oversized + MerelyEntitled + Justified + CannotJudge. YearlyPrice and Currency are empty when the price list has no usable row for the licence (never 0). YearlyCost = YearlyPrice x Seats, empty with the price.
DROP VIEW IF EXISTS Room_LicenceSummary;
CREATE VIEW Room_LicenceSummary AS
WITH s AS MATERIALIZED (SELECT SkuPartNumber, MIN(Class) AS Class, MIN(Tier) AS Tier, COUNT(DISTINCT RoomKey) AS Rooms, COUNT(*) AS Seats,
                               SUM(Outcome = 'Dead') AS Dead, SUM(Outcome = 'Oversized') AS Oversized, SUM(Outcome = 'Merely entitled') AS MerelyEntitled,
                               SUM(Outcome = 'Justified') AS Justified, SUM(Outcome = 'Cannot judge') AS CannotJudge,
                               MIN(YearlyPrice) AS YearlyPrice, MIN(Currency) AS Currency
                        FROM Room_LicenceSeat GROUP BY SkuPartNumber)
SELECT SkuPartNumber, Class, Tier, Rooms, Seats, Dead, Oversized, MerelyEntitled, Justified, CannotJudge, YearlyPrice, Currency,
       CASE WHEN YearlyPrice IS NOT NULL THEN ROUND(YearlyPrice * Seats, 2) END AS YearlyCost
FROM s;
