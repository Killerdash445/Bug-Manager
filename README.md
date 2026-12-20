<h1 align="center">
  <img src="docs/images/bug-manager-banner.jpg" width="100%" alt="Bug Manager">
</h1>

<p align="center">
  <strong>Track friendly swarms across your Factorio world.</strong><br>
  See which bugs travel together, find a group on the map and share the terrain it explores.<br>
  Each player chooses which details to see. Admins decide which teams share information.
</p>

<p align="center">
  <a href="friendly-bug-map/info.json">Version <strong>3.0.0</strong></a>
  &nbsp;·&nbsp; Factorio <strong>2.1</strong> (tested on <strong>2.1.25</strong>)
  &nbsp;·&nbsp; <a href="LICENSE">MIT license</a>
</p>

<p align="center">
  <strong><a href="https://mods.factorio.com/mod/friendly-bug-map">Install from the Mod Portal</a></strong>
  &nbsp;·&nbsp; <a href="#on-the-map">Player controls</a>
  &nbsp;·&nbsp; <a href="#set-up-team-sharing">Admin setup</a>
  &nbsp;·&nbsp; <a href="#temporary-orders">Swarm orders</a>
  &nbsp;·&nbsp; <a href="#move-a-stuck-bug-to-a-hostile-team">Traitor permissions</a>
  &nbsp;·&nbsp; <a href="#multiplayer-and-upgrades">Server guide</a>
  &nbsp;·&nbsp; <a href="friendly-bug-map/changelog.txt">Changelog</a>
</p>

> [!TIP]
> **Testing 3.0.0** · Pair with Bug API 2.0.0 for all features. Keep a backup and the original mod versions before opening an existing save.<br>
> Install [Bug API 1.3.0 or later](https://mods.factorio.com/mod/bug-api) and Bug Manager on the server and every client. Use the same versions everywhere. Adaptive travel times need **Bug API 1.4.0 or later**. Orders, automatic defence and traitor transfers require explicit admin setup. Existing grants carry forward.
>
> **After an API update** · Bug Manager requests interface version 1. If a required command is unavailable, orders pause while map tracking continues. As an admin, open **Administration → Server → Diagnostics** and select **Check Bug API again**. Restore a compatible build if the problem persists. New orders use native navigation unless an admin selects an experimental profile.

## On the map

Open **Bug Manager** beside the hotbar. If the shortcut is hidden, pin it from the **⋮** menu. New saves start with no sharing rules, so [set up a source and receiving team](#set-up-team-sharing) first.

| I want to… | Where to go | Who can use it |
| --- | --- | --- |
| Hide the overlay on my map | Biter button in remote view | Everyone |
| Filter my markers | Right-click the biter or open **My map** | When allowed by the team |
| Find a swarm | **Swarms → Locate group** | Players with map access |
| Send a swarm | **Orders** or **Swarms → Start here** | Players authorised by a rule |
| Review recent results | **Activity** | Your last five orders on this team |
| Move a stuck bug to a hostile team | **Overview → Mark a traitor** | Players authorised by a rule |
| Choose marker styles and names | **Administration → Map → Team display** or **Sources** | Admins |
| Set up sharing or remote access | **Administration → Sharing** or `/bug-map config` | Admins |

A group labelled **Fox Swarm: 237 bugs** shows where those bugs were last seen together. The marker follows them as tracking updates. Tracking leaves the swarm’s orders alone. Nearby groups can show single-line labels on opposite sides of their map positions. At distant zoom levels, dense labels can still overlap.

### Personal map controls

In remote view, use the **biter** in the shared mod toolbar. Your choices leave teammates’ maps, discovery, refresh and ordinary Factorio blips alone.

| Action | Result |
| --- | --- |
| Click | Toggle your overlay. A crossed-out biter means hidden. |
| Right-click | Open **My map**. Personal changes save immediately for your current team. |
| Shift-click | Show the overlay and cycle through **Follow team preset**, **First line only**, **Counts only**, **Icons only** and **Automatic by zoom** when allowed. |

In **My map**, choose **Automatic by zoom** for team labels up close, counts at medium distance and icons farther out. Crowded groups can drop the second line or use an icon. Open **Swarms** for the full breakdown. Enable **Show travel arrows** for an estimate based on movement between updates when the group count stays the same. Set your own marker size (75–125%) and opacity (50–100%) when the team allows it.

**Active orders are marked automatically** on groups you can view and command. In **My map → Mission filter**, choose **All groups with status icons** to include idle groups, **Hide order icons** for plain markers, or filter by mission. In remote view the rule must allow remote orders. A red target means Attack, a blue shield means Defend and yellow arrows mean Patrol. The grey pause icon means **Idle**. This means no Bug Manager order is visible to you. The bugs may still be moving under Factorio’s control. A marker matches if any member of the group is assigned. Its count includes the whole group.

**Example** — Choose **Counts only** and set **Minimum group size** to **10+** to keep larger swarms visible without their names. Counts fall back to icons wherever the team hides numbers. **First line only** removes the second line of Detailed labels.

Select a **Source team** and untick **Show this team's markers on my map** to hide it. Type filters keep a mixed group if any selected type matches. Its count still includes the whole group. Minimum size applies to mobile units only. **Reset my filters and labels** restores team defaults for your current team.

**Find a group.** Open **Swarms** and search the current surface by team, map name, nickname or group number. Filter by bug family, named groups or active orders. Select a result for its composition, distance and last coordinates. **Locate group** centres the map there and circles a visible marker for three seconds. Live viewing still needs normal Factorio visibility.

**Save a nickname** to recognise a group in your own list. Clear the field and save to go back to the team label. You can name up to 32 groups. Names stay with the group number while it exists. A split or merge can create a new number.

**Order from the list.** Choose an allowed command and click **Check recruits** for a live estimate. **Start here** uses that location as the centre of the search, so nearby eligible bugs may join too. You still review before sending. A charted position alone does not grant permission or live visibility.

<p align="center">
  <a href="docs/images/group-search.png"><img src="docs/images/group-search.png" width="900" alt="The group finder on panel-test, with Fox Swarm selected and Locate group beside it"></a><br>
  <em>Earlier interface shown. Open Swarms for the largest groups first. On the minimap, the two labels sit on separate lines.</em>
</p>

## Set up team sharing

> [!TIP]
> **Just installed?** The rule list starts empty. Choose two teams that already exist in your save. One owns the bugs and the other receives their map information.

1. **Open the panel as an admin.** Click **Bug Manager** beside the hotbar and choose **Administration → Guided setup**. You can also open **Sharing rules** with `/bug-map config`.
2. **Choose a direction.** For **Swarm → Builders**, set **Source force** to *Swarm* and **Receiving force** to *Builders*. Builders will receive information from Swarm’s eligible bugs. Tick **Share in both directions** to share the other way as well.
3. **Choose the outputs.** Start with **Icons only**, **Explore** or **Full map**. Adjust the switches below, review the optional orders, traitors, units and surfaces steps, then check the summary and click **Apply**. Use **Sharing rules → Add rule** to track another team.

| Rule output | What Builders sees in this example |
| --- | --- |
| **Show markers** | Icons and labels for Swarm’s eligible bugs. |
| **Discover terrain** | New terrain around those bugs, which stays charted after they leave. |
| **Refresh discovered terrain** | Periodic updates around those bugs in chunks Builders has already charted. |

<p align="center">
  <a href="docs/images/sharing-rule.png"><img src="docs/images/sharing-rule.png" width="900" alt="The sharing-rule editor showing two forces, three map outputs and a 16-tile radius"></a><br>
  <em>The preview above Apply shows the teams, sharing direction, outputs and radius.</em>
</p>

### Administration

| Section | What you can change |
| --- | --- |
| **Sharing** | Manage rules or check an online player's access from their current view. Duplicating a rule leaves command and traitor permissions off. Deletion needs a second click. |
| **Swarms** | Set order limits, grant traitor access, manage colonies and choose navigation. |
| **Map** | Change this team's display, source names and filters. |
| **Server** | Adjust tracking load, inspect diagnostics and review recent activity. |

## Temporary orders

### Send a swarm

1. Open **Bug Manager → Orders** with an empty cursor. Choose the team whose bugs you want to use. You’ll see the commands your admin has allowed.
2. Choose a command and **click the bugs first**. If they cannot join, the hint tells you why. Click another group without reopening the panel.
3. Choose the destination or patrol stops. Escort uses your character. Check **Send up to**, then click **Send order**. Use **Change target** to keep the starting point or **Undo last stop** to correct a patrol. **Reselect bugs** starts over. Every stop and recruit needs live visibility.

**See plenty of bugs but cannot select them?** Roaming bugs can look idle. Ask an admin to check **Include wanderers** on the granting rule. Modded bugs may also need an entry under **Units → Include prototypes**. A team’s minimum and the bugs it keeps behind must both fit in the group.

**Order ends before departure?** Try recruiting farther from the fight. Bugs that engage an enemy while waiting to leave can drop out of the order. Enabling wanderers keeps existing combat orders and reservations protected.

**Reading the preview** — Cyan rings show the recruitment area and up to 32 candidates. Dashed lines connect the stops in order. Gold rings show the destination or combat radius. A red ring flags a stop that looks obstructed for the largest recruit in the preview. The preview checks the stop itself. Factorio chooses the walking path, so a clear stop can still be unreachable. For Move and Patrol, smaller squads must get closer to each stop. The ring adjusts when you change the squad size.

**If an order stops** — Check the message before trying again. For a blocked route, pick open ground with a clear approach. If too few bugs were free at departure, choose a larger group. With Bug API 1.3.1 or later, the remaining bugs can continue if some leave and the squad still meets the rule’s limits.

| Order | After choosing the bugs |
| --- | --- |
| Move | Click a point to travel there and wait. |
| Attack | Click an area to engage the swarm’s usual enemies within 12 tiles by default. |
| Defend | Click a point to guard against enemies within 8 tiles by default. |
| Gather | Pick a rally point. Gather recruits within 32 tiles. The rally radius grows from 6 to 12 tiles as the group gets larger. |
| Patrol | Pick 2–12 stops within the admin limit. Choose **Finish route** to end selection early. The swarm waits at each stop for the configured time and repeats the route for the allowed laps. |
| Escort | Confirm to guard your character. The target follows your character, even in remote view. |

Choose **View active order** on Overview or open **Orders** to check progress, the destination, detached bugs and available reinforcements. **Activity** keeps your last five results for the current team. Orders appears when you have permission on this surface. Remote view has a separate grant.

The command icon follows the group on its normal marker. **Map pin** marks one charted destination for you. Dashed lines guide visible groups toward the target through up to two charted turns. A blue circle shows the guard area for Defend and Escort. This is a guide to the current leg. Switch off the line under **My map** to keep only the pin. **View target** centres on it. The sender or an authorised admin can **Recall swarm** to request a return. If enabled, **Cancel order** releases the bugs where they are. Both actions keep the shared cooldown.

**Follow swarm** centres remote view on a visible member. Both the rule and your Factorio permission group must allow remote view. Losing access stops the camera following the swarm. After a loss, the sender or an admin can use **Reinforce** if enabled. A request searches within 16 tiles of the surviving group for matching, visible units. The active order shows how many replacements have joined and the total budget. A search can fail if no eligible bugs remain.

**Travel time** · With Bug API 1.4.0, new Move, Attack, Defend, Gather and Patrol orders allow two to five minutes to reach each stop. Distance and the slowest unit type set the allowance. The time shown while travelling is a limit. Time at the stop begins on arrival. The whole mission, including the return, still has a hard limit of just under an hour.

**If the squad stops** · Orders distinguishes a group that has barely moved from one that paused along the way. This uses the centre of the group, so individual bugs may still be moving. Check recent orders for the failed patrol stop and lap or how many bugs arrived. Try a clearer exit, a closer stop or a smaller squad. If the remaining group succeeds, the result shows how many bugs left the group.

Survivors try to return home after the last stop. Combat, blocked paths or timeouts can end a mission early. Escort keeps its own timer and requests a return if you disconnect, leave the surface or go out of range.

### Grant access

Open **Administration → Swarms → Swarm orders → Edit selected rule**. Choose a direction between friendly teams or teams with a mutual ceasefire. For **Swarm → Builders**, allow Builders to command Swarm, tick the commands and clear **Admins only**. Leave **Player names** empty for all Builders or list exact names from the save, separated by commas. Grant remote view separately and click **Apply**.

- The first matching order grant on the surface sets access and limits. Defaults are 10 bugs, 256 tiles, 30 seconds per stop and a shared 120-second cooldown. One order can run per source team across all players, rules and surfaces.
- **Use preset** selects commands. Copy another rule’s limits without copying its direction or player permissions. Open **Advanced settings and command limits** to customise each command. Blank values inherit the rule defaults.
- **Guard radius** sets the Defend and Escort engagement area. **Escort follow distance** sets how far the player moves before the guard point updates, by default 8 tiles. Both accept 3–24 tiles. Escort checks for a new target at most once every two seconds.
- **Allow cancellation** lets the sender or an authorised admin release the swarm in place. **Let teammates cancel orders** extends this to teammates authorised for that command. It grants no extra recall or reinforcement access.
- A replacement budget of zero disables reinforcements. Choose manual requests or automatic replacement. Total replacements cannot exceed the initial group size. Choose **Cautious**, **Normal** or **Aggressive** for an attack radius of 8, 12 or 18 tiles. The corresponding Defend and Escort radii are 4, 8 and 14 tiles. These settings apply only to the assigned swarm.
- Set a longer **Player cooldown** to give teammates a turn. Adjust patrol laps, retries, defenders left behind and the percentage of surviving bugs that triggers retreat. **Performance** sets the server limit for simultaneous player orders and nest guards. **Recall all swarms** requires confirmation and queues returns. Check recent activity before issuing new orders.
- Bug API samples up to 256 nearby units. Existing groups and reservations stay protected. **Include wanderers** accepts solo wander commands, including ones a script can imitate. For modded units, enable the rule’s unit override and list eligible prototypes under **Units**. Keep the total to 64 types.
- Replacing or disabling the granting rule stops its order. Cooldowns survive saves and restarts.

### Combat profiles

With **Bug API 1.8.0 or later**, go to **Administration → Swarms → Combat**.
Choose the team that owns the bugs. Select a behaviour, review its description,
then choose **Review changes → Apply to team**. Native keeps normal area attacks.
Existing orders keep their original settings.

| To change | Use |
| --- | --- |
| What to attack | Choose a target priority. Only Attack can receive permission to target a blocking hostile wall. |
| What to protect | Defend prioritises approaching threats. Escort favours enemies closer to the protected position. |
| When to withdraw | Choose a threat threshold per surviving bug. Existing loss limits and timers still apply. |
| Who can reinforce | Follow the sharing rule, allow manual requests only, or switch replacements off. Existing caps still apply. |

These settings apply to new player orders. They grant no command access.
If a saved profile needs an unavailable API feature, restore **Native** or
update Bug API before sending combat orders. Keep friendship mutual if you
want peace after the order ends. Factorio resumes control on release.

### Navigation profiles

Open **Administration → Swarms → Navigation**. Choose the team that owns the bugs, then click a profile to save it. New orders from every authorised team use that choice. Escort, return trips and existing orders keep their usual movement.

| Profile | When to try it | Minimum Bug API |
| --- | --- | --- |
| **Native** | Default Factorio movement with Bug Manager's usual recovery. | 1.3.0 |
| **Adaptive** | Check short detours near the goal against each bug type. | 1.5.0 |
| **Wide** | Look for extra space first, then try ordinary clearance. | 1.5.0 |
| **Regional** | Try longer crossings and check for obstructions ahead. | 1.6.0 |
| **Route memory** | Recheck nearby routes and try to avoid danger observed in charted areas over the last 30 seconds. | 1.9.0 |
| **Column** | Send groups in waves, starting with the bugs nearest the target. | 1.7.0 |
| **Front** | Divide the swarm across its direction of travel before departure. | 1.7.0 |

**Squad departures** apply to the first leg when more than 25 bugs travel at least 32 tiles. Up to four squads walk toward the same target, then regroup. Check **Orders** for the number sent and the sizes of the squads. One recall or cancellation covers all of them. The team cooldown stays the same.

All profiles except Native are experimental. Spreading departures can reduce crowding but take longer. **Use native for all teams** overrides saved profiles for new orders. **Restore team profiles** reactivates supported choices. Unavailable profiles fall back to native movement.

## Manage a team and surface

Under **Administration → Swarms → Teams**, choose a team, surface and mode. These controls work independently of sharing and are off until you **Review → Apply changes**.

- **Evolution** sets the team’s actual evolution on that surface. Leave **Start %** blank to keep its current value. Set bounds and rates in percentage points per minute, per lost nest or per unit of pollution at a sample point. Use tapering to slow growth near the limit. Managed updates can overwrite changes made by other mods.
- **Expansion** sends eligible bugs from an existing nest to establish a new one. Centre remote view on that nest and use **Use view**, or enter its coordinates. Set recruitment, spacing, population limits and teams to avoid. Successful expeditions consume one settler. Optional population, pollution and evolution thresholds can delay settlement. Factorio’s own expansion continues.
- **Nest defence** responds to hostile damage on this team and surface. Choose a recruitment radius, group size, defenders to leave behind, duration and cooldown. Guards share the source team’s cooldown with player orders.
- Copy settings between profiles of the same kind. Choose a new location where required. A copied profile leaves starting evolution blank.
- **Hold steady** and **Slow growth** change evolution rates and leave the starting value blank. Check the bounds before applying. **Small trips** and **Regular trips** change the interval, settler count and number left behind. Other expansion settings stay as entered.

**Review** shows the proposed starting evolution or expedition size and timing. **Reload** refreshes status and discards unsaved edits. **Stop** ends just the selected mode. Stopping expansion cancels its pending expedition. Existing nests and current evolution remain. `/bug-map off` pauses tracking, player orders and nest defence. Evolution and expansion continue. `/bug-map clear` also stops managed profiles.

**Administration → Server → Diagnostics** includes Bug API totals across all mods. A dash means that counter is unavailable. Route memory uses separate observations for each source, surface and receiving team. Using **Native** for all teams keeps saved choices and stops new orders from using route memory.

## Move a stuck bug to a hostile team

> [!WARNING]
> **Confirmed transfers are permanent.** The bugs can fight back and may survive. Disabling the rule or uninstalling the mod leaves them on their new team.

1. **Choose your view.** Stand near the bugs or, if remote access is enabled, centre the camera on them and zoom in. You need live visibility of every bug. A last-known marker alone is insufficient.
2. **Select the bugs.** Clear your cursor, open **Bug Manager → Overview → Mark a traitor** and click one bug or drag around several from the same team.
3. **Check the count and destination.** Confirm the transfer or choose **Cancel**. Press **Q** by default to put the picker away. Changing views or surfaces cancels the selection.

**For admins** — Access starts off. In **Sharing rules → Edit → Traitors**, tick the line naming the team that may act and the team whose units it may move. For an allied **enemy → player** rule, choose **player can mark enemy units as traitors** and the separate **traitor** destination. One-way sharing is enough. Two-way rules have an independent reverse permission.

| Setting | How it works |
| --- | --- |
| Destination | Bug Manager creates **traitor** on the first confirmed transfer. A team already using that name is protected. The built-in **enemy** destination must be hostile to the acting team and different from the source. |
| Range, units, wait | Defaults to 16 tiles, 10 units and 5 seconds per player. Choose 1–128 tiles, 1–50 units and 0–3,600 seconds. |
| Player names | Optionally enter up to 64 exact names from the save, separated by commas. This list is independent of order access. |
| Admins only | Restricts the action to admins on the permitted team. |
| Allow remote view | Off by default. Applies to the permitted directions of this rule. Remote range starts at the centre of the view. Nearby and remote selections share a cooldown. |
| Other units too | Allows eligible modded units alongside vanilla biters and spitters. Review the rule’s filters for soldiers, fish or other creatures first. |

A unit reserved for an order blocks the entire transfer. Wait for its release or select different bugs. All selected units must be in live view and pass the same permission, surface and unit filters. The first matching grant for each unit sets its limits. For example, if the first grant allows nearby biters and the second allows remote biters and spitters, only spitters are available remotely. Clearing the last permitted direction in a draft also clears **Allow remote view**.

If tracking changes while you are selecting, reopen Bug Manager and select again. An invalid unit or a ceasefire with the destination cancels the entire transfer. The server logs confirmed transfers. If a source, receiver or destination merges, an admin must review and re-enable affected grants.

## Make a busy map readable

Admins manage the receiving team under **Team display**. The **Personal options** menu allows labels and filters, filters alone or the team view only. Restrictions temporarily override saved choices. Everyone can still hide their own overlay.

**Team cap** limits markers per surface. Leave it at **0** for automatic or set a lower ceiling. For example, with a server cap of 32 and a team cap of 16, Balanced allows 16 markers and Minimal allows eight. Hover over the team marker total to see how many alternate drawings players share. Personal filters never add groups beyond the team limit.

- **Name or filter a source.** Open **Sources** in the admin panel. Choose a source, enter a **Map name** and click **Apply name**. Apply a blank name to restore the team name. These choices affect everyone on the receiving team.
- **Choose a preset under Team display.** Balanced and Detailed reduce text as you zoom out. **Minimal** shows icons only. **Balanced** shows the swarm name and total, with family counts in **Swarms**. **Detailed** adds a second line listing up to three unit types by count, with a remainder for the rest. **Individual** gives each unit its own marker. Saves using the former Detailed preset keep that view under Individual.
- **Keep scouts visible and text sparse.** Set **Minimum bugs for an icon** to 1 and **Minimum bugs for a label** to 10. A group of nine keeps its icon and exact finder count. Individual units count as one. Both thresholds default to 1 and apply only to mobile bugs.
- **Keep nests on a crowded map.** Set **Reserved nest slots** and click **Apply marker limits**. With a cap of 32 and four reserved slots, up to four eligible nest markers get priority on each surface. Unused slots go to the largest remaining groups. The default reservation is zero. Discovery and refresh continue beyond the display limits.
- **Distinguish sources.** Select a source and set a short prefix such as **N** and a label colour such as `#FFD166`. Click **Apply label style**. Clear the fields to restore the defaults. Each receiving team has its own styles.
- **Narrow one rule.** Open **Units** or **Surfaces** and enable the relevant override to choose creatures or surfaces for that rule. You can include modded units, exclude a soldier prototype, or skip space platforms and sandbox surfaces. For nest icons, enable both spawner tracking in the rule or map defaults and **Show tracked nests** for the receiving team.

## Multiplayer and upgrades

**Administration → Server → Diagnostics** shows the installed versions, tracking and API status. If a loaded Bug API stops answering correctly, Bug Manager pauses new orders and retains saved order references and cooldowns. Check compatibility, then use **Check Bug API again**. An operation may finish while the connection is paused. A missing required mod or a startup failure still needs a matching installation or backup.

Install **Bug Manager** and **Bug API 1.3.0 or later** with Factorio **2.1.25 or later in the 2.1 series**. Match versions on the server and all clients. Space Age is optional. With **Informatron 0.5.0 or later**, press **I** (default) and select **Bug Manager → Swarm orders** for player instructions. **Admin controls** explains permissions, cooldowns, reinforcements and colony settings. [Preview the in-game guide](docs/images/informatron-guide.png).

<details>
<summary><strong>Missing a swarm or seeing an old position?</strong></summary>

- **Missing traitor button after reconnecting.** Use `/bug-map reset-ui` and select **Overview**. If an active grant is blocked, check the message above the tabs. If no grant appears, check the receiving team, rule direction and **Admins only** setting. **Allow remote view** requires a team grant.

- **Ordinary blips but no labels.** Check the biter button in remote view, then right-click and check your filters. An admin can check the server’s **Show bug markers** switch, team limits and active rules for this surface. A rule referencing a missing team waits until that team exists or the rule is edited.
- **An empty group finder.** Check the viewed surface and clear the search. Individual-marker mode has no grouped entries to locate. The panel reports when the marker limit hides groups.
- **A position that looks old.** Check **Last update** in the panel. An admin can inspect `/bug-map status` and use `/bug-map refresh` to queue a pass. If tracking is stopped, resume it with `/bug-map on`.

</details>

<details>
<summary><strong>Updating an existing save or removing the mod</strong></summary>

Apply any open rule edits. Back up the save and matching mods together. If upgrading from 1.3.x, install Bug API alongside Bug Manager on the server and every client. Test a copy before replacing the server save. To roll back, restore the original save and mods together. Loading the save upgrades tracking automatically. Sharing rules, custom names, personal display choices and player-created tags carry forward. Upgrades from the older team-wide marker system remove its tags and use personal overlays. Upgrading closes older panels and clears unsaved editor drafts. It removes detached Bug Manager labels and restarts unfinished tracking work. Open the new panel with the hotbar shortcut or `/bug-map reset-ui`.

To pause tracking for everyone and remove Bug Manager’s markers, use `/bug-map off`. Before uninstalling, run `/bug-map clear`, save the game, stop the server and remove the mod. Discovered terrain remains on the map.

</details>

<details>
<summary><strong>Testing and performance</strong></summary>

**Multiplayer** · Two clients joined a local Factorio 2.1.25 dedicated server with Bug Manager 3.0.0 and Bug API 2.0.0, first with the base game and then in a 91-mod setup. Scripted checks confirmed separate map views, permission checks at confirmation and one shared cooldown when both players submitted orders in the same tick. On the base game, the player who hid their overlay reconnected while their teammate stayed online. Both kept their settings.

**Compatibility** · A separate 91-mod session exercised all six orders with one connected client. Upgrade tests covered 40 archived builds. Test a backup of your own factory before updating a shared server, especially if other mods also issue unit commands.

**Server load** · A dedicated 91-mod test tracked 12,000 bugs with 2,400 assigned to 24 holding orders for 20 minutes of game time. Stopping tracking cleared orders, reservations and markers. The test used a controlled map with no connected clients. Performance on a busy factory will vary.

For a busy server, try **Settings → Mod settings → Map → Performance preset → Low load**. For a quieter map, reduce the team marker cap or let players choose **Counts only**. Hiding your personal overlay leaves the server’s terrain updates running.

</details>

## Working with the source

For a development copy, place the `friendly-bug-map/` directory in Factorio’s `mods/` directory and load one copy of the mod. Keep the internal name `friendly-bug-map` so existing saves recognise it. [Browse the Lua source](friendly-bug-map/) · [Version and dependencies](friendly-bug-map/info.json)

To contribute a translation, copy the English locale files to `locale/<language-code>/` inside the mod. Translate the values after `=` and preserve the keys and placeholders such as `__1__`. [English locale files](friendly-bug-map/locale/en/)

## Reuse and credit

Feel free to adapt Bug Manager for your server, publish a fork or reuse the code in your own Factorio mod. You don't need to ask me first.

**Reusing the code?** Keep the copyright and permission notices with all copies or substantial portions of Bug Manager. The easiest way is to include the [MIT licence file](LICENSE).

**Publishing your project?** A credit in your README or Mod Portal description is optional and helps other modders find the original.

> Based on [Bug Manager](https://github.com/Killerdash445/Bug-Manager), created by **Killerdash117**.
