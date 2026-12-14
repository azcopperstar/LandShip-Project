VEHICLETRAX CHANGE LOG

Send suggestions for features & improvements to: [info@aeronauticaltrax.com](mailto:info@aeronauticaltrax.com)

----------------------------------
----------------------------------
Version: 2026.12.15 Build: 171

ADDED

## Service Items
- Virtual odometer tracking: for vehicles with virtual miles (such as a vehicle towed behind an RV), each service item can now track the Actual odometer, the Virtual odometer, or Both, so tire rotations and differential service can follow towed miles while engine oil follows the engine. With Both, the item is due when either odometer reaches the interval.
- Virtual miles on service records: records for vehicles with virtual miles have a Virtual odometer field, saved with the service and used for "since last service". Services logged before this update have no virtual reading, so log one new service to start virtual tracking.
- Due cards show the odometer: Next Service Due, Maintenance Status and the vehicle's service list label remaining distance "(virtual)" when it is measured on the virtual odometer.

## Vehicles
- Virtual odometer in the list: vehicles with virtual miles now show an Odometer (Virtual) line under the odometer, formatted for your region.

## Attachments
- More places: Vehicles, Service Records, Trip Log, Items, Systems, Vendors, Additions, Subscriptions and Projects now have an Attachments section, like Parts and Fuel Log. Renaming a record offers to move its attachments to the new name.
- Any file type: attach Word, Excel, CSV and other files as well as PDFs, images and text. Files without a built-in preview open in Quick Look, and any attachment can be shared.
- Viewer controls: the attachment viewer toolbar has zoom in, zoom out and fit for PDFs, and zoom, reset and rotate for images. A button hides the details panel for more room, and the viewer window can be resized on Mac.
- Custom kinds: choose Add New Kind… in the attachment's Kind picker to type your own. Once saved on an attachment it appears in the Kind list for every attachment, on all your devices.
- Add menu: the + button now offers Choose File, Photo Library and, on iPhone and iPad, Scan Document, which combines scanned pages into one PDF.

## Photos & Attachments
- Zoom and pan: the full-screen photo viewer now supports pinch to zoom (up to 6x), drag to pan, and double-tap to toggle between fit and zoomed in.
- Viewer controls: a control bar adds zoom in, zoom out, reset, rotate left, rotate right and share. Rotation changes the view only and isn't saved to the photo.
- Image attachments: images opened from a record's Attachments section use the same zoom, pan and rotate, with buttons in the toolbar.

## Parts
- Multiple vehicles per part: a part can now be assigned to any number of vehicles, for a part that fits more than one. In the part editor, tap the vehicle row to open a checklist and check as many as you need. Leave all unchecked, or choose All Vehicles, for a part that fits everything. Existing parts are unchanged.
- Shared parts in the list: with one vehicle selected, a part that is also assigned to other vehicles shows an "Also:" line naming them. With All Vehicles selected, each part lists every vehicle it applies to.
- Pickers and reports: a part now appears in the part pickers on service records and items, the Fluids brand picker, service interval parts, and the Parts and Parts Compliance reports for each vehicle it is assigned to. Low-stock alerts on the Dashboard count a part if any of its vehicles is in scope.
- Vehicle renames: renaming a vehicle also updates it on parts shared with other vehicles.
- New systems: entering a new System on a multi-vehicle part creates that system for each assigned vehicle.

## Trip Log
- Overnight Stay: Travel End now has an Overnight Stay section for lodging and camping costs. Pick a type (Hotel and Campground are built in, or choose New Category… to add your own), then the number of nights (defaults to 1) and the cost per night.
- Stay name: pick the hotel or campground from names you've used on earlier travel logs, or choose New Name… to enter one.
- Stay notes: a notes field for details like the room or space number.
- Fuel log names at stops: the Linked Fuel Log picker on an enroute stop now lists fuel logs by name instead of date, location and quantity (a day is added only when two logs share a name), and a renamed fuel log shows its new name there. A stop that creates a new fuel log has a New Fuel Log Name field.
- Towed distance to date: with a towed vehicle selected, the travel log shows the total distance that vehicle has been towed across all travel logs, live while editing and as Towed to Date in the details.
- Odometer tenths: the travel log's start and end odometer can now be entered and shown with a tenth (12,345.6). The vehicle's own odometer stays a whole number, rounded from the arrival reading.
- Fuel math in the stats: the travel stats, vehicle totals and group totals now list Fuel at Start, Fuel Added and Fuel at End above Fuel Used, set off with thin lines, so start + added − end = used can be checked.
- Boxed statistics: the travel statistics, vehicle totals and group totals are grouped into tinted boxes for time and distance, fuel, cost, and fluids and other, so each kind of figure stands apart.
- DEF used: the travel stats, vehicle totals and group totals have a DEF box with DEF at Start, DEF Added, DEF at End and DEF Used, so start + added − end = used can be checked. DEF Added includes DEF logged at enroute stops and DEF entered as a fuel log (with fueling or DEF only) dated during the trip. The vehicle totals cover every record for the vehicle: DEF level before the earliest record, all DEF added, and the level after the latest. Where only the eighths level was recorded, the amount is worked out from the vehicle's DEF capacity. The DEF box also shows DEF per Fuel, the DEF used for each unit of fuel as a ratio to 1 and a percent (for example .05:1 (5.0%)). It also shows distance per DEF (for example mi/gal).
- Active travel bar (iPhone): while a travel log has been started but its ending odometer and engine hours are still blank, a bar at the bottom of every screen shows the elapsed time, distance so far, fuel added and stops, with an End Travel Day button that opens the log at Travel End and an Add Stop button that opens it at the next empty enroute stop. A Live Activity mirrors the running travel log on the Lock Screen and in the Dynamic Island, with a running timer (and the app name beside it in the compact island), so it stays visible when you switch to another app. Each sets the arrival time of Travel End or the new stop to now.
- Boxed enroute stops: each enroute stop in the travel log details is grouped into Stop Details (titled with the stop's reason), Fuel, Cost and Fluids boxes, and now shows its pump price.
- Boxed fuel log stats: the fuel log's statistics since the previous fueling and its vehicle totals use the same tinted boxes, and the Fleet Snapshot fuel figures are boxed too.
- Start values at Travel End: the odometer and hours at travel start show under the travel end fields for reference, and the end values can't be set below them.
- New logs start from the last one: a new travel log now carries over the trip group, the towed vehicle and its name, and the departure coordinates from the previous log for that vehicle, along with the start location it already used.
- Totals: nights and overnight cost (nights × cost per night) show in the Travel End details, Travel Stats, vehicle totals and group totals.

## Fuel Log & Trip Log
- Title capitalization: Log Name, Group Name, stay category and name, and every Location field now capitalize the first letter of each word as you type.

## Vehicles
- Title capitalization: Name, Manufacturer, Model, Trim, Engine, Transmission, component names, tire info, Place Purchased, Owner, Location and the insurance Provider and Policy Holder now capitalize each word as you type.
- All caps: the VIN/registration, license plate/tail number, and engine and transmission serial numbers are entered in capitals.

## Edit Forms
- Title capitalization everywhere: names, manufacturers, locations, vendors and contacts, shops, providers and similar fields on Parts, Records, Items, Systems, Vendors, Projects, Subscriptions, Warranties, the logbook and compliance forms and Quick Add now capitalize each word as you type.
- All caps for identifiers: part, lot, serial, PO, invoice and ticket numbers, STC numbers, license plates, tail numbers, airport codes, currency codes and ZIP/postal codes are entered in capitals.

## Checklists
- Challenge and response: each checklist item (and sub-item) now has a Challenge, such as "Park Brake", and a Response, such as "SET". Items you already have keep their name as the challenge.
- Ticked-off items: a checked item greys out, and returns to its own colors when unchecked.
- Separator: optionally place a colon, hyphen, dash, dots or arrow between the challenge and response.
- Colors and bold: set the challenge and response colors independently, with a Default button to clear either one, and bold either one on its own. Styles show in the checklist and on the PDF report.
- Reports: the PDF shows the response and separator on each line, and the CSV export adds Item Response, Item Separator, Challenge Color and Response Color columns.

## Fuel Log & Fleet Cards
- Fleet card discounts: the fuel log and each travel log fuel stop have a Fleet Card picker (Greenlane and Open Roads are built in, or choose New Card… to add your own) and a Discount Price per unit. With a card chosen, Pump Total, Discount Total and Savings are calculated; with no card, the fields stay as they were.
- Pump Price: the fuel price per unit is now labeled Pump Price.
- Totals: Discount Fuel Cost (what you actually spent: Fuel Cost less savings) and Fleet Card Savings are added under Fuel Cost in the travel log's trip totals, vehicle totals and group totals, and to the fuel log's totals. The average fuel price in the travel log stats uses the discount price where a fleet card applied, and vehicle and group totals show an Average Fuel Price the same way, and the Fuel Cost in the stats, vehicle totals and group totals is now labeled Pump Price Fuel Cost. The fuel log reports and CSV include the card, discount price, discount total and savings.

## Dashboard
- Fleet Snapshot fuel: the Fleet Snapshot card and its full screen now track fuel by vehicle (quantity, pump cost, discount fuel cost, savings and average price), and a new Fleet Cards section shows each card's fills, fuel, amount spent and savings.
- Trip Groups: each group shows its total overnight nights and cost on the card and in the full Trip Groups screen.

FIXED

## Trip Log
- Enroute stop arrival times: a stop's arrival time could snap back to the trip departure time after you set it, such as when you re-entered fuel or linked a fuel log. A stop's time is now only seeded from departure once, for a brand-new stop.

## Backup & Restore
- Backup crash on iPhone and iPad: a backup could copy every earlier automatic backup into itself, growing to several GB until the app was closed. Backups now correctly leave the automatic backups folder out and stay small. Automatic backups made on iPhone or iPad before this fix may be very large, so delete them in Manage Auto-Backups to free the space.
- Crashes at launch: automatic backup could start several times at once while the app was opening, using enough memory for iOS to close the app without warning. Only one automatic backup now runs at a time.
- Interrupted backups: if the app is closed in the middle of an automatic backup, automatic backups switch themselves off instead of repeating on the next launch. Turn them back on in Settings.

CHANGED

## Backup & Restore
- Backup size: the Backup Complete screen now shows the total size of the backup.
- Last backup lines: the sidebar now reads "Last Manual 3/4/26 2:05 PM 47 MB" and "Last Auto …", with the size of each.

## Dashboard
- Next Service Due intervals: now based on the item's own intervals. Miles, hours and days remaining are shown only when the item has that interval set, since not every vehicle tracks miles or hours.
- Next Service Due warnings: Coming Up now appears only when an item is within 100 miles, 10 hours or 30 days of due (Due Soon within 25 miles, 2.5 hours or 7 days), instead of a share of the interval. The Remaining value is now the highlighted one rather than Due At.
- Next Service Due card: each item now shows the same circular remaining-% ring as the full screen. The ring turns yellow under 20% remaining, orange under 10% and red under 3%, and is labeled "by mi" (or your distance unit), "by hours" or "by days" to show which measure the percentage reflects.
- Insurance Expirations: each expiring policy has a Renew Policy button that opens a date picker (defaulting to one year out) and saves the new expiration date to the vehicle.
- Fluids & Service Intervals: vehicle names now show in blue so each vehicle stands out.

## Parts
- Part pickers: parts with no vehicle assigned now appear in the part pickers for every vehicle, the same as parts marked All Vehicles. They were previously left out.

----------------------------------
----------------------------------
Version: 2026.11.10 Build: 150

ADDED

## Parts
- Custom units: the Unit picker on parts entries now remembers units you type in. Enter a unit that isn't in the list, press return or tap out of the box, and it's added to the picker for every parts form. Units are stored on this device.

FIXED

## Regional Formatting
- Currency now matches your region: the Dashboard cards and PDF reports always showed US dollars ($) while other screens used your device's currency. Everything now uses your region's currency, symbol and separators.
- Decimal numbers follow your region: hours, fuel, distances, costs, coordinates and file sizes no longer always use a period as the decimal separator (for example 12,5 instead of 12.5 where that is the local style).
- Thousands separators on distances: odometer, mileage and distance values in lists, forms and the Dashboard are now grouped the way your region writes them (123,456 or 123.456) instead of showing as 123456.

----------------------------------
----------------------------------
Version: 2026.11.06 Build: 148

ADDED

## Help & Getting Started
- Change bars: lines that are new or updated in Help and Getting Started now show a thin accent bar in the margin, with a "New or updated" key at the top of each screen.
- iCloud Sync section: explains the sync status line, the activity popup, what each status means, and what to do about a sync warning.
- Reports & Export section: covers PDF reports, Export CSV, and the reports specific to each app.

ADDED

## Mac Lists
- Double-click to edit: double-clicking an item in the second column opens its form directly in edit mode, with no need to select it and then press Edit. Works in Vehicles, Parts, Fuel Log, Trip Log, Service Records, Items, Systems, Vendors, Additions, Subscriptions and Projects.

## Settings
- New record titles: choose the default title given to anything created with the Add button. Type your own text and insert the item name, date, date and time, time or vehicle name; a live preview is shown. Off by default, and synced to all your devices.
- Date & Time Format: choose how dates (28OCT2026, 28 Oct 2026, 10/28/2026, 28/10/2026, 2026-10-28 or System) and times (24-hour, 12-hour or System) are shown in lists, forms and reports. Synced to all your devices; the standard style is unchanged until you pick another.

## iCloud Sync
- Sync status line: a small line under the sidebar logo shows whether iCloud is idle, uploading, downloading, paused or has failed, with the time of the last successful sync.
- Sync activity popup: tap the status line for a live clock and a scrollable log of recent uploads, downloads and problems, each showing how long ago it happened. The log is kept between launches.
- Email Developer from the popup: copies the full sync log and opens a message to support with the version, sync state and latest entries. Copy Log and Clear Log are there too.
- Blocked uploads are explained: if one item or an iCloud-side problem is holding up your uploads, the app now says so (naming the record or field) and tells you your data is safe on the device, instead of showing a generic failure.

## Vehicles
- Fluid brand: each fluid entry now has a Brand / Part field. Pick from the parts for that vehicle (plus any marked All Vehicles) or enter a new name, with an option to save the new name as a part for that vehicle.
- Service Intervals: track the recommended interval for each service task (oil change, tire rotation, etc.) in distance, hours and/or months, shown in a grid on the vehicle. Service names are user-definable, and distance uses your own unit from Settings.
- Fluids and parts per service: each service interval can list the fluids it needs (with quantities from Fluids Used) and the parts it needs, picked from this vehicle's fluids and parts (plus any marked All Vehicles).
- Fluids and intervals on the report: the Vehicles PDF report now lists each vehicle's Fluids Used and Service Intervals in the Capacities & Tires column.

## Checklists
- PDF report styling: set the header font size, item and sub-item font size, bold and text color for each checklist's PDF report, all from Edit Checklist.
- Report page width: choose the PDF page width from 3 to 17 inches to fit your needs; items wrap to the new width.
- Completion history option: choose whether the list of times completed is printed at the end of the report.
- Tips on an info button: the checklist list now keeps its how-to tips behind an info icon, like the checklist items screen, shown as a small popup on iPhone.

FIXED

## iCloud Sync
- Harmless delays no longer look like failures: when the system postpones a sync (for example in Low Power Mode), it is now logged as "deferred" and retried automatically, without the failure banner.

## Vehicles
- Renaming a vehicle keeps its data linked: fluids, airworthiness directives, inspection cycles, component times, haul-outs, surveys, pilot logbook and sea service entries now follow the new name when you choose to update linked records.
- Renaming a part or fluid keeps service intervals linked: renaming a part now also updates fluid brands and service interval parts, and changing a fluid's component or type offers to update the service intervals that use it.

## Checklists
- Renaming a checklist no longer detaches its items: its items now always follow the new name, and the "update linked records" prompt is gone.
- Edit Checklist on Mac: the form now scrolls, labels are no longer cut off, long descriptions wrap, the Notes box is smaller, and the title shows the checklist name.

CHANGED

## Help & Getting Started
- Brought up to date: Dashboard customization and the optional cards, Fluids Used and Service Intervals, Linked Records, Parts categories and inventory, Sub Service Items, All Vehicles items, the new Settings options, checklist report styling, and the Backup warnings file.
- Updated quick start: the walkthrough is now 11 steps and adds date/time format, service intervals, Dashboard customization and CSV export.

## Vehicles
- Model year goes back to 1920: the Model Year picker on Edit Vehicle now starts at 1920 instead of 1980, for classic and vintage vehicles.

## iCloud Sync
- Gentler when iCloud slows us down: if iCloud asks the app to wait, the app now pauses its own background saves and shows "Paused by iCloud" instead of counting it as a sync failure.
- Restore saves in smaller batches: restoring a backup now writes records in chunks of 200, which is easier on iCloud when the data uploads afterward.
- Reset Local Store backs up first: Debug Tools now makes a full backup (kept in Manage Auto-Backups) before deleting local data, and cancels the reset if the backup fails. The reset no longer deletes existing backups.
- Sync warnings say not to reset: when an upload is blocked, the banner now advises contacting support rather than resetting or reinstalling, since that would discard changes that haven't uploaded.

## Checklists
- Cleaner PDF header: the vehicle line and the "Description:" label are removed from the report; the description prints as plain text.

## Dashboard
- Inactive vehicles hidden from service cards: Usage Since Last Service, Fleet Maintenance Status (and System Hotlist), Next Service Due and Recently Completed Service no longer include vehicles marked inactive.
- iPad uses one column again: dashboard cards stack in a single column instead of being split across two.

----------------------------------
----------------------------------
Version: 2026.11.01 Build: 135

ADDED

## Vehicles
- Fluids Used sub-form: track the fluid type and quantity required for each fluid-filled component (engine, transmission, rear axle, etc.), shown and editable from the vehicle record.
- Component name and fluid type are user-definable: pick from your previously entered values or type your own instead of choosing from a fixed list.

## Parts
- Display Category field: assign a category to each part, picked from previously entered categories or typed fresh.
- Parts list grouped by category: the Parts list now groups parts into category sections, with uncategorized parts collected under "NO DISPLAY CATEGORY".

FIXED

## Dashboard
- Inventory Status crash: the dashboard no longer crashes when two suppliers share the same name.
- Vehicle-scope banner could show an impossible count: "Totals limited to X of Y vehicles" now reflects your actual vehicle list instead of a stale saved list, so renaming or deleting a vehicle no longer leaves it showing the wrong numbers.
- Inventory Status card was capped at 5 items: it now lists every low or out-of-stock part instead of truncating with a "+N more" caption.

## Debug Tools
- Debug window fixed on Mac: it now scrolls and no longer cuts off labels or log lines.
- Email debug log: new Email… button opens a message to support with the log copied for pasting.

## Backup & Restore
- Backup crashed the app after automatic backups piled up: backups no longer include the automatic-backups folder, which had been nesting every earlier backup inside each new one until the app ran out of memory.
- Backup could crash on large datasets: a file that couldn't be fully read (e.g. an iCloud file still downloading) no longer crashes or stops the whole backup — it's skipped and listed in a Backup_Warnings.txt file inside the backup, plus a note in the success message.

CHANGED

## Dashboard
- Vehicle-scope banner now shows how to change it: a short note below it points to the slider icon for adjusting which vehicles count toward totals.

----------------------------------
----------------------------------
Version: 2026.09.20 Build: 125
NOTES
- This is a major revision with many fixes and new features.  
- Email us (using the above link or the link on the Resouces tab) with suggestions for improvements, application features or issues with the application.

ADDED

## Dashboard
- New customization sheet: (slider icon in the toolbar) lets you choose which cards are shown and drag to reorder them. The scheme is saved to your account and applies on every device.
- New vehicle checklist: in the customization sheet lets you exclude specific vehicles from "All Vehicles" totals across every card.
- New "Inventory Status" card: lists inventory-tracked parts that are low or out of stock, with a detail view grouping parts into Out of Stock, Low Stock, and Well Stocked.
## Location
- Business name lookup improved: the Location field's location button now finds the actual nearby business name (e.g. a gas station or shop) instead of just a street address.
- Nearest businesses shown: Location fields on Fuel Log and Travel Log list the 2 closest businesses by name and distance, each with a "Use" button, instead of auto-filling.
- Road name fallback: if no nearby business is found, the road name is shown for reference (not fillable).
- Current location shown: a caption below the field displays your current latitude/longitude.
- Home Location: set a Home location in Settings from your current position — it becomes the top "Use" choice whenever it's closer than the nearest business.

## Vehicles
- Added Wheel Stud Size, Wheel Nut Socket, and Wheel Nut Torque: text fields to the Tire Information section.
- Weight scale reading fields to the Weight Data: section (all axles except trailer) and Total Rolling Weight (all axles combined) are computed and displayed automatically.
- CAT Scale Tickets sub-form: Each vehicle can store unlimited weigh station tickets.
- Ability to link vehicle records together: to track different aspects of the same physical vehicle (e.g. Chassis, Engine, Body/House).
- Linked to [vehicle]: if the vehicle links to a master, and "Linked vehicles: [names]" if the vehicle is itself a master.

## Parts
- Inventory Tracking card: on each part — a "Track Inventory for this Part" checkbox reveals Quantity On Hand, Reorder Point, and Reorder Quantity fields.
- Consuming an inventory-tracked part on a service record: automatically subtracts the quantity used from that part's inventory, and restores it if the service record is later deleted or the part/quantity is changed.
- Remaining inventory is now shown next to the part: on the Parts list, on Service Items, and on the service record that consumed it, with a low-stock warning once quantity on hand falls to or below the reorder point.

## Fuel Log
- Fuel Type picker overhauled: replaces the old fixed Gasoline/Diesel/EV/Hybrid list with a worldwide catalog of gasoline grades, ethanol blends, diesel grades, biodiesel/renewable diesel, gaseous fuels, EV charging types, and specialty/historic fuels, grouped by category.
- DEF fields now key off fuel family, not an exact match: DEF/AdBlue tracking appears for any diesel-family fuel type, not just the literal "Diesel" tag, so it keeps working now that diesel is split into several grades.
- Field to track DEF price per gallon: DEF remaining in 1/8 increments
- Exit Time field added below Date/Time: so a fuel log records both arrival and departure the same way a travel log's enroute stop does.
- Edit form is reordered to match a travel log's enroute fuel stop:
- Fuel Level Start and Fuel Level End quantities: are now editable too, matching the travel log.
- DEF Cost (DEF added times its price) below DEF Price: the same way fuel shows Cost below Price.
- Fluid Checks button now matches a travel log's enroute stop:
- Fuel line on each row now also shows price per unit:
- The section header now shows Total Fuel, Total Cost, and Average Cost/Unit:

## Trip Log
- Date/time field for each enroute fuel stop:
- Option to attach up to 3 photos to each enroute fuel stop:
- Exit time field for each enroute fuel stop:
- "Other" stop reason: opens a text field to enter a custom description.
- Comments field added to each enroute stop for free-form notes:
- Trip Group field added to each travel log record: Groups allow related trip legs to be associated under a named group.
- Stop Location field no longer auto-fills with current location:
- Enroute stop fields stay hidden: on a new stop until a Stop Reason is chosen.
- Each trip row now shows both "Total Enroute" (start to end) and "Underway": (total enroute minus time spent at enroute stops) time.
- The Quantity field on an enroute stop is hidden unless Stop Reason is set to "Fuel":
- Each trip row now shows Group (if assigned): Total Miles, and Total Fuel used, together on one line (e.g. "Group: Trip A   142mi   15.2gal").
- "Total Enroute" time line: on each trip row is replaced with "Fuel Burn" for that individual leg
- The section header now shows Total Miles: Total Fuel, and Average Economy on one line, plus Time Underway and Average Speed on a second line, for the currently listed trips.
- Each enroute fuel stop now records: Fuel Type, Fuel Level Start, Fuel Level End and DEF Level. 
- An enroute stop's entry and exit times are now stored: as "not recorded" until they are actually set, rather than defaulting to whenever the record happened to be created.
- Each enroute fuel stop can now be linked to a fuel log that already exists:
- "Create Fuel Log" toggle: on an enroute stop only appears once Stop Reason is set to "Fuel". 
- Each enroute stop's "STOP 1"…"STOP 6" heading: now sits on a filled banner rather than being a thin centred label, so it's obvious where one stop's fields end and the next begins.
- An enroute fuel stop's Odometer and Engine Hours: now sit directly below Location, with Fuel Type under them, ahead of the tank readings and the amount added.
- An enroute fuel stop's fields are reordered to follow the order things happen:  Fuel Level Start now sits between Location and Quantity, and Fuel Level End directly below Quantity.
- Each enroute fuel stop can now have its Fuel Level Start, Fuel Level End and DEF Level: quantities typed in directly, the same as Travel Start and Travel End.
- The fuel quantity beside the Fuel Level dropdown on Travel Start and Travel End is now editable: for vehicles with a digital fuel readout where an exact figure beats an eighths estimate. 
- An enroute fuel stop now records DEF: price per unit alongside DEF Added, saved to the stop's linked fuel log.
- Oil Added is now on its own row: at the top of the Fluids Added group instead of sharing a row with DEF Added.
- The "Fluid Checks" button on Travel Start, Travel End: and each enroute stop now shows how many were done.
- A "Fluid Checks" button has been added: to the Travel Start and Travel End sections.

## Trip Log & Fuel Log
- A "Fluid Checks" button that opens a popup sheet:
- A stop's Exit Time can no longer be set earlier than its entry Date/Time:
- DEF Level End now fills in automatically: as DEF Level Start plus DEF Added, capped at the tank's capacity, the same way Fuel Level End derives from the amount of fuel added. It can still be overridden by hand.
- DEF fields: (DEF Level Start, DEF Added, DEF Price, DEF Level End) only appear when Fuel Type is set to "Diesel", on an enroute fuel stop as well as the fuel log.
- New "DEF Level Start" field: records the DEF level before adding any, sitting directly above DEF Added on both an enroute fuel stop and the fuel log.
- Tank readings in the detail views: now show the actual quantity next to its fraction.
- DEF now tracks an actual quantity: not just an eighths estimate.

## Trip Statistics
- Three computed time fields:  Total Elapsed, Time Underway and Engine Time.
- Vehicle Totals: the same three time fields accumulated across all trips — Total Elapsed, Underway Hours, and Engine Time.

## Service Records & MX Items
- "Transfer to Additions":  a new LINK TO ADDITIONS card in the service record edit form allows each part and labor line item to be individually transferred into the Additions tracker.
- Added a custom tracking field to each service record:  user defines a field name, unit of measure, and numeric value to track anything beyond Miles/Engine Hours (e.g. Water Gallons).
- Service Items now show remaining inventory: next to any inventory-tracked part picked for that item.
- Up to 5 embedded sub service items per record: a new SUB SERVICE ITEMS card lets one service record cover several service items from the same visit — an oil change, a filter swap, and a tire rotation, say, all in the same shop stop — instead of splitting them across separate records. Each of the 5 slots can be picked from your Service Items list or typed manually, with its own Description and Labor Cost field. Item 2 only appears once Item 1 has a name, Item 3 once Item 2 does, and so on through Item 5, the same progressive reveal Trip Log already uses for its 6 enroute stops. Picking a Database Item copies its description and labor cost into the record as a one-time snapshot: it stays exactly as copied even if that Service Item's own cost is edited afterward, so a saved record always reflects what the visit actually cost at the time. Sub-item labor rolls into the record's Grand Total, its cost-per-mile and cost-per-engine-hour figures, the read-only SUB SERVICE ITEMS summary, the PDF report's Costs column and summary block, and the Dashboard's Cost Snapshot (month-to-date, last-90-days, year-to-date, and the top-spend chart). Re-picking a different Database Item on the record replaces every previously-copied sub-item, the same way it already replaces the description, vendor, and parts.
- Service Items can now be marked "All Vehicles": the Vehicle field on a Service Item template can be set to a new "All Vehicles" choice instead of one specific vehicle, for a generic task like "Check Oil Level" or "Inspect Fire Extinguisher" that applies fleet-wide rather than to one vehicle's particular maintenance schedule. An "All Vehicles" item shows up alongside a vehicle's own items in the Database Item picker and in all 5 Sub Item pickers on a service record, and in the Service Items list itself even while that list is scoped to one specific vehicle. Note that Dashboard's Next Service Due and Maintenance Status cards still compute a due date against one vehicle's odometer/hours, so a generic "All Vehicles" item won't produce a due-date on those cards — the same limitation parts already have, since parts never tracked service intervals either.
- Service Items can bundle up to 5 sub-items of their own: a Service Item template now has the exact same SUB SERVICE ITEMS card as a service record, letting a "master" item (e.g. "50-Hour Service") list up to 5 other Service Items it's meant to cover. Picking that master item on a service record's Database Item picker now imports its whole bundle in one step — all 5 of the master's sub-items are copied straight into the record's own SUB SERVICE ITEMS slots, on top of the record's usual description/vendor/parts copy — instead of picking each one by hand. The import is a one-time snapshot of the master's own sub-items only (one level deep — a sub-item's own bundle, if it has one, isn't expanded further), and re-picking the master item later re-imports and replaces whatever sub-items were there before, the same overwrite-on-repick behavior as every other field that copies from a Service Item template.
- Each of a service record's 5 sub-items now has its own multi-line Comments field: sitting below that sub-item's Labor Cost, for notes specific to that one piece of work — what was actually found or done, a part substitution, anything worth remembering next time. Picking a Database Item for that slot seeds Comments from that Service Item's own Item Notes field, the same one-time-snapshot copy already used for Description and Labor Cost, so re-picking a different item replaces it too; from there it's freely editable and independent of the source item. It only shows in the read-only summary when something's actually been typed, same as the record's other optional fields. On the read-only Service Record details screen, each sub-item now renders as its own card (SUB SERVICE ITEM 1 through 5) instead of one shared card divided by lines, matching the separation the PART 1...PART 5 cards already use.
- A Service Item's own bundled sub-items now get the same Comments field: each of the 5 slots on a Service Item template (e.g. "50-Hour Service") has a Comments field just like a service record's does, seeded the same way from the picked sub-item's Item Notes. When that master item is later picked on a service record, the record's SUB SERVICE ITEMS import now carries each sub-item's Comments along too, instead of leaving that slot's Comments blank.
- New "Mark as Sub-Item" field on Service Items: a checkbox in SERVICE ITEM DETAILS flags an item as meant to be picked as a sub-item rather than a standalone item — useful for granular tasks like "Check Coolant System Level" that rarely stand on their own. A flagged item shows "(Sub-Item)" after its name everywhere Service Items appear in a picker dropdown (the main Database Item picker, every Sub Item picker on a service record, and every Sub Item picker on another Service Item's own bundle), so it's easy to tell apart from a standalone master item at a glance. The flag is purely a label — it doesn't hide the item from any picker or stop it from being picked as a master item too.
- The Service Items list now shows both sides of the sub-item relationship: a master item's row lists its bundled sub-items under a "Sub-Items:" heading, one bullet per sub-item (with that sub-item's labor cost, if any) right under its parts, and any item marked "Mark as Sub-Item" gets an orange "SUB-ITEM" tag next to its name plus an orange-tinted card background — vs. the usual blue — so browsing the list makes it obvious at a glance which items are meant to stand alone and which are meant to be picked into something else.
- New "List Sub-Items Last" checkbox above the Service Items list: when checked, every item marked "Mark as Sub-Item" moves to the bottom of the list, after all standalone items — the active sort still governs order within each of those two groups, it just no longer interleaves sub-items among the standalone ones. The setting is remembered between visits to the list.
- An "All Vehicles" item now says so on its row when a specific vehicle is scoped: previously the row only showed a vehicle name while browsing "All Vehicles" itself, so a generic item mixed into a single vehicle's list looked identical to that vehicle's own items with nothing to explain why it showed up there.
- Each embedded sub-item on a service record or Service Item now gets its own card in the edit form: previously all 5 slots (ITEM 1 through ITEM 5) shared one long card, separated only by a banner and a divider. Each slot is now its own card, matching how PART 1 through PART 5 already stand apart, so it's easier to see where one sub-item ends and the next begins. Sub-items on a Service Item's read-only details screen got the same split (matching the service record details screen, which already had it).

## Project List
- "Transfer to Additions":  same link-to-Additions capability added to the project item edit form.

## Settings
- New "Fuel Log — Fluid Checks": section in Settings.
- New "Configure Fuel Types…" screen: choose which fuel types appear in the Fuel Type picker; the selection syncs across your devices.

## Help & Feedback
- New "Send Feedback" form: under Resources on iPhone/iPad, and in the Support section of Help on Mac. 
- What's New now groups each version's entries: under the area they affect, each on a faint tinted heading, rather than running them together as one long list.

## Backup & Restore
- New "Automatic Backups" section: lets you choose how often & how many recent backups to keep. 
- The backup date under the Backup button is now two separate, independently tracked lines:
- When restoring while iCloud sync is active, you can now choose "Resync from iCloud": (re-downloads vehicle/service data fresh from iCloud) or "Restore Exact Snapshot" (forces the backup's database back in exactly as saved).

## PDF Reports
- Reports were redesigned: with a consistent portrait layout, combined data categories, an in-report vehicle picker, and a totals summary specific to each report's own data.

## Data Export
- New "Export CSV" button on every report screen: produces a full spreadsheet of every field behind that report — not just what's shown on the PDF — including resolved names like a vehicle's display name instead of its raw ID.
- You choose where the file goes: CSV export uses the system save/share sheet instead of a fixed folder, so it can go straight to Files, Mail, or any other app.

FIXED

## Vehicles
- Vehicle name not persisting after edit: (EditVehicle.swift): updateItem() was writing to dataSet.name but not dataSet.displayName.
- Editing a vehicle's Name now warns that other records: reference the vehicle by name and might lose their link if the name changes. On Save, the user can choose to automatically update all of those records to the new name, or save without updating them.
- A newly created vehicle's Name field now starts blank: with a "(New Vehicle)" placeholder instead of showing its internal placeholder ID.

## Fuel Log
- The edit form now re-reads the record when opened: so values written by a travel log's enroute stop (DEF price, quantities, levels) appear instead of whatever was loaded the first time the form was shown.
- Saving no longer discards the value in whichever field you were still typing in:

## Trip Log & Fuel Log
- Exact typed fuel and DEF quantities are no longer replaced: by their eighths equivalents every time the record is opened.
## Service Records
- Miles and Engine Hours are no longer show:n in the records list when their value is 0.
- Renaming a Service Item now also updates every sub-item slot that referenced it: previously the rename-cascade prompt only fixed up a record's own Database Item link, so a rename could silently orphan any of the 5 sub-item slots (on a service record or on another Service Item's own bundle) that pointed to the renamed item by name.

## Backup & Restore
- The post-backup summary dialog is now scrollable:
- Creating a backup no longer freezes the app while it scans your data:
- Backups now include hidden support files that were previously skipped:
- Selecting a folder that isn't actually a valid backup now shows an error: instead of silently reporting "Restore complete" with nothing restored.
- If a restore is interrupted partway through (e.g. low disk space), your existing data is now safely rolled back: instead of being left partially overwritten.
- After a successful restore, the app now requires a full restart: to finish loading the restored data safely.
- When iCloud sync is active, restoring no longer automatically overwrites: your local database with the backup snapshot.

----------------------------------
Version: 2026-05-21
ADDED
- Added 'Settings' item to set the screen presented each time the application is opened. 
- Checklists: Added option to change header background and text colors on individual checklist.
- Added: Fields in 'Vehicles' database table to track warrenty data.  Displayed and edited in Garage > Vehicles section.  unlimited warrenties can be tracked for different components (engine, chassis, tranmission...).
- Added: Sort descending and accending to all views and persist all choices to be restored on next view.
- Added: Last backup date below left 'Backup' menu item.
- Added: Fields to Vehicle table to track component serial numbers.
 
FIXED
- MacOS version only. Within 'Vehicle Financials - Improvements': if an entry did not have both a category and sub-category entry in the database, a crash of the application would result.  Corrected code to account for the above in MacOS code.
- 'Vehicle Financials - Improvements': when a different vehicle is selected from the dropdown, the '+' add new record button in the menu does not respond until a current record is selected.  Corrected code.
- 'Vehicle Financials - Improvements': when the + add new record is selected the new record should be pre-populated with the selected vehicle (if one is selected, if not leave blank). Corrected code.
- 'Vehicle Financials - Improvements': when add record is selected, a new record is being created and added to the list, but the editadditions.swift form doea not always open with the new record. Corrected code.
- All PDF report generations on MacOS would not print and raised a 'not available' dialog. Corrected code.
- Several forms had top menu items duplicated. Corrected code.
- Corrected size of upper menu item 'report' on all forms to make room for text.
- Improved dashboard page cards telemetry data displays.
- For service items, the name of the item will be locked after initial creation.  Since the name of the item is used to generate telemetry data, changing the name would corrupt the telemetry calculations.


CHANGED
- Removed build number from version header on forms. 
- Removed presented graphic from several sections due to display performance.
NOTES
- 

----------------------------------
Version: 2026-03-22
ADDED
- Added Additions module with full CRUD operations including DisplayAdditions, EditAdditions, and PDF report generation. This module allows users to track vehicle additions and modifications with comprehensive reporting capabilities.

- Added Subscriptions module with complete functionality including DisplaySubscriptions, EditSubscriptions, and PDF report generation. Users can now manage recurring vehicle-related subscriptions and expenses with detailed tracking and reporting.

- Added Projects module with DisplayProjectList, EditProjectList, and dual PDF reporting (ProjectList and PunchList reports). The LivePunchListView provides real-time project tracking, enabling users to manage vehicle-related projects and punch lists efficiently.

- Added CheckLists module with DisplayCheckList, LiveCheckListView, and PDF report generation for checklist items. This feature enables users to create, track, and complete vehicle maintenance and inspection checklists with live updates and comprehensive reporting.

- **NEW: Sub-Items Feature for CheckLists** - Major enhancement to the CheckLists module with hierarchical task management:
  - Create unlimited sub-items within any checklist item for detailed task breakdown
  - Collapsible/expandable sub-items sections with automatic expansion on load
  - Visual completion indicators showing completed (green checkmark) and in-progress (orange dotted circle) sub-item counts at a glance
  - Full editing capabilities for sub-items including name, description, notes, and completion dates
  - Customizable section names - rename "Sub-Items" to "Steps", "Tasks", or any custom label per parent item
  - Smart completion logic: checking a parent automatically completes all sub-items, and completing all sub-items automatically marks the parent as complete
  - Context menu support for quick actions: add sub-items, edit names, expand/collapse editors
  - Inline editing with double-tap on section names and item names
  - Cascading deletion: removing a parent item automatically removes all its sub-items
  - Compact, space-efficient design with expandable editors for detailed sub-item information

	- Enhanced dashboard with new AdditionsCost tracking component (DashboardView+AdditionsCost.swift), providing users with visual insights into vehicle addition expenses and cost tracking across the fleet.

FIXED
- Added close button to MacOS changelog display.
- Fixed SwiftData compatibility issue with PersistentIdentifier storage by implementing UUID-based parent-child relationships for sub-items

CHANGED
- Updated CheckListItem model to support hierarchical relationships using itemID and parentItemUUID properties
- Enhanced LiveCheckListView with sub-items display and management capabilities
NOTES
- Sub-items feature uses UUID-based relationships for SwiftData compatibility and CloudKit sync support 

----------------------------------
Version: 2025-12-22
ADDED
- Added dialogs to Fuel Log, Trip Log, Service Records and Service Items that displays if 'All Vehicles' is selected and a new record is created.
- Added this change log to be displayed once with each new version.

FIXED
- 
CHANGED
- 
NOTES
- 

----------------------------------
Version: 2025-12-22
ADDED
- Initial release of VehicleTrax.
- SwiftData model container with CloudKit sync and local fallback.
- macOS Help window and custom Help menu command.
- Settings presented as a sheet from the main UI.
FIXED
- 
CHANGED
- 
NOTES
- 
