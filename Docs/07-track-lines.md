# Track lines

Sometimes you know the route a craft meant to follow but not where along it the trouble happened. In that case, draw the route as a track line and deploy search objects along it. Each object gets a drift start time to match when the craft would have reached that point. In OpenSARP this is the **Waypoints** manager.

## What a track line is

A track line is a series of waypoints joined by straight segments:

- The first waypoint is the departure point or LKP.
- The last waypoint is the intended destination.
- The waypoints between them are the turning points.

Take a fisher who left port to check traps at three spots and come back before dark. Both ends of the line are the port, and the three trap positions are the turning points.

The app works out the time the craft would reach each waypoint from a single speed and the time at the first waypoint, or from the times at the first and last waypoints. The speed is constant along the whole line.

A scenario has one track line. It is saved with the scenario.

## The Waypoints manager

Open **Waypoints** from the sidebar's **Managers** list. It has four sections:

- **Trackline**: the waypoints, listed as WP1, WP2, … with their positions and times (GMT).
- **Target speed and timing**: the speed or the times, and the line's length.
- **Initial position error**: the fix and DR errors given to the objects deployed.
- **Deploying targets**: where and which search objects to deploy.

### Drawing the track line

1. Tap **Add waypoints on map**.
2. Tap the departure point, then each turning point in order, then the destination. Each tap adds a waypoint to the end of the line.
3. Tap **Stop adding waypoints**.

You can also long-press (or right-click) the map and choose **Waypoint** to add a point at the end of the line.

Don't worry about placing the points exactly; they are easy to move.

### Setting speed and time

Choose the **Timing**:

- **By speed**: enter the **Target speed** (kn, default 6), the craft's speed along the line, and the **Time at WP1**, when the craft left the first waypoint.
- **By time**: enter the **Time at WP1** and the time at the last waypoint (**Time at WP*n***). The app shows the **Target speed** that takes the craft along the line in that time. On a line of two or more waypoints, the last time must be at least 30 s after the first; otherwise a warning shows and **Deploy Targets** is unavailable.

**Time at WP1** defaults to the scenario clock. **Length** shows the length of the line.

The app works out the time at each later waypoint from the distance along the line and the speed, and lists it under the waypoint. Change any value and the times update.

### Editing the track line

- **Move a waypoint**: drag its square pin on the map, or type its position in its **WP*n*** field in the list.
- **Insert a waypoint**: touch and hold a waypoint in the list (WP2 or later) and choose **Insert waypoint before**. The new waypoint goes halfway along the leg before it; drag it or type its position.
- **Delete a waypoint**: swipe left on it in the list, touch and hold it in the list and choose **Delete waypoint**, or long-press (or right-click) its pin on the map and choose **Delete**.
- **Clear the line**: tap **Clear trackline**. This removes the waypoints only; search objects already deployed stay.
- **Show waypoint labels**: shows WP1, WP2, … beside the pins.

Waypoints added on the map always go at the end of the line; use **Insert waypoint before** for a point between two others.

## Initial position error

The objects deployed get an initial position error X = fix error + DR error:

- **Fix error** (default 0.1 NM) and **DR error** (default 0 NM).
- **DR error growth**:
  - **Fixed**: every object gets the DR error as entered.
  - **Grows from each waypoint**: each waypoint counts as a fix. The DR error grows by the **Craft** percentage of the distance run since the last waypoint, so it is back to the entered value at each waypoint.
  - **Grows from WP1**: the DR error grows by the **Craft** percentage of the distance along the line from WP1.
- **Craft** (shown when the DR error grows): the craft whose DR percentage is used, from the same table as the **DR error calculator** for search objects (see [Search objects](06-search-objects.md#fix-and-dr-error-tables)).

## Deploying search objects

1. Under **Deploy**, choose where to put the objects:
   - **At waypoints**: at every waypoint, both ends included.
   - **Equally spaced**: at the number of places set by **Targets: N** (2 to 50, default 5), evenly spaced by distance along the line. Both ends are always included, so 5 gives the two ends and three places between them.
2. Open **Undrogued types** and **Drogued types** and turn on each type to deploy. The 1 person raft without drogue is selected to start with. One object of each selected type goes to each place, so the total is places × types.
3. Tap **Deploy Targets** (**Redeploy Targets** once objects have been deployed).

> Note: **Targets: N** is the number of places, not the number of objects.

What the deployed objects get:

- **Drift start**: the position along the line, and the time the craft would have reached it.
- **Label**: the place number (WP1, WP2, … in order along the line, even when equally spaced).
- **Leeway**: the default for the type, with or without drogue.
- **Initial position error**: the **Fix error** and the **DR error** (grown as set under **DR error growth**).
- **Colour**: taken in turn from the first eight colours of the palette.

The **Targets** manager opens when deployment finishes.

## Working with deployed objects

Deployed objects are ordinary search objects. Edit them in the **Targets** manager like any other (see [Search objects](06-search-objects.md)). In particular:

- **Change the leeway** if it differs from the default for the type.
- **Deactivate** places or types you want to set aside.

A change to one object doesn't affect the others.

The app remembers which objects were deployed from the track line. Changing or clearing the track line leaves them as they are. **Redeploy Targets** replaces all of them, edited ones included, with a new set; objects you added by hand are kept. **Clear *N* deployed targets** removes the deployed objects without deploying new ones. To keep an edited object through a redeployment, set it up again by hand.

With the Monte Carlo model, you can also cover a voyage with a single object instead of several: give it a release line from the LKP to the end of the route, and a release window for the time the craft would take to sail it (see [Search objects](06-search-objects.md#monte-carlo-leeway-seeding-and-likelihood)).

## Differences from CANSARP 5

- There are no left-click modes. **Insert waypoint before** in the list replaces Insert Node; there is no Drag Track Line or Lock Track Line, so the whole line can't be dragged at once.
- There is no Search Object List tab and no check box to activate or deactivate a type at every place at once; **Clear *N* deployed targets** replaces Clear Search Objects.
- Colours are given in turn to each object, not one colour per type across all places.

*Adapted from the CANSARP 5.0 User Manual (Canadian Coast Guard, 2008 draft), chapter 7.*
