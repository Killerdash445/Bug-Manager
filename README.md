<h1 align="center">
  <img src="docs/images/bug-manager-banner.jpg" width="100%" alt="Bug Manager">
</h1>

<p align="center">
  <strong>Follow friendly swarms, share the terrain they explore and send them on temporary missions.</strong><br>
  Players control their own maps. Admins choose which teams share information and who can give orders.
</p>

<p align="center">
  <a href="friendly-bug-map/info.json"><strong>Bug Manager 3.0.0</strong></a> ·
  Factorio <strong>2.1.25+</strong> (2.1 series) ·
  <a href="https://mods.factorio.com/mod/bug-api"><strong>Bug API required</strong></a> ·
  <a href="LICENSE">MIT</a>
</p>

<p align="center">
  <strong><a href="https://mods.factorio.com/mod/friendly-bug-map">Mod Portal</a></strong> ·
  <a href="#set-up-team-sharing">First setup</a> ·
  <a href="#on-the-map">Map controls</a> ·
  <a href="#temporary-orders">Give an order</a> ·
  <a href="#administration">Admin guide</a> ·
  <a href="#troubleshooting">Troubleshooting</a> ·
  <a href="friendly-bug-map/changelog.txt">Changelog</a>
</p>

## Start here

Install **Bug Manager** and **[Bug API](https://mods.factorio.com/mod/bug-api)** on the server and every client.
Use matching versions everywhere. **Bug API 1.3.0** is the minimum for Bug Manager 3.0.0.
Choose **Bug API 2.0.0** for all features. Space Age is optional.

> [!IMPORTANT]
> **A new save starts with no sharing rules.** An admin must [choose which team's bugs to track](#set-up-team-sharing).
> Tracking alone leaves the bugs' orders and diplomacy unchanged. Commands, hostile transfers and colony management each need separate setup.

| I want to… | Start here |
| --- | --- |
| Open Bug Manager | Click the **biter beside the hotbar**. Pin **Bug Manager** from **⋮** if hidden. |
| Hide icons and labels just for me | Click the **biter in the remote map toolbar**. Terrain updates continue. |
| Find a particular group | **[Swarms](#find-a-swarm) → Locate group** |
| Send bugs or check a mission | **[Orders](#temporary-orders)** or **Overview → View active order** |
| Let a teammate issue commands | **[Administration → Swarms → Swarm orders](#grant-access)** |
| Move a stuck bug to a hostile team | **[Overview → Mark a traitor](#move-a-stuck-bug-to-a-hostile-team)** |
| Recover a missing panel | Run `/bug-map reset-ui` in game. |

**Updating a server?** [Back up the save and matching mods first](#multiplayer-and-upgrades).
For an in-game guide, install [Informatron](https://mods.factorio.com/mod/informatron) 0.5.0 or later, press **I** by default and choose **Bug Manager**.

## Set up team sharing

**Admin · Bug Manager → Administration → Guided setup**

For example, suppose **Swarm** owns the bugs and **Builders** wants to see them.
The arrow follows the flow of map information, **Swarm → Builders**.

1. Choose **Swarm** as the **Source force** and **Builders** as the **Receiving force**. Both teams must already exist in the save.
2. Choose **Icons only** for charted ground, **Explore** to reveal new ground or **Full map** to also refresh it. Adjust the three outputs independently.
3. Review units and surfaces. Leave orders and traitor transfers off for tracking alone.
4. Check the summary and click **Apply**. Open **Swarms** on a surface with eligible bugs after the first update.

| Output | What Builders receives |
| --- | --- |
| **Show markers** | Grouped icons and labels for eligible bugs. |
| **Discover terrain** | Newly charted terrain around those bugs. It stays visible after they leave. |
| **Refresh discovered terrain** | Periodic updates around bugs in chunks Builders has already charted. |

Discovery follows chunk boundaries. The rule shares the bugs' surroundings. It does not copy the source team's entire map or provide continuous radar coverage.

For another rule, run `/bug-map config` as an admin and choose **Add rule**.
**Share in both directions** adds reverse sharing. Grant command access separately for each direction.
A rule with a missing team waits until the team exists or an admin edits the rule.

## Temporary orders

### Send a swarm

**Player · Bug Manager → Orders** &nbsp; · &nbsp; [Grant access as an admin](#grant-access)

1. **Choose a team and command.** Start with an empty cursor. You see the orders available to you on this surface.
2. **Click the bugs first.** Pick a group away from combat. If too few bugs can join, click a different group without reopening the panel.
3. **Choose the destination.** Select a point, an area or a route. Escort uses your character.
4. **Review and send.** Adjust **Send up to**, check the preview and click **Send order**. Use **Change target**, **Undo last stop** or **Reselect bugs** to correct a selection.

| Order | What to select | What the swarm does |
| --- | --- | --- |
| **Move** | One point | Walks there and waits. |
| **Attack** | Centre of an area | Engages its usual enemies within 12 tiles by default. |
| **Defend** | A position to protect | Guards an 8-tile radius by default. |
| **Gather** | A rally point | Recruits within 32 tiles. The rally radius grows from 6 to 12 tiles with group size. |
| **Patrol** | 2–12 stops, within the rule's limit | Visits each stop, waits and repeats for the allowed laps. Choose **Finish route** to end selection early. |
| **Escort** | Confirm your character | Guards your character as you move, even while your camera is in remote view. |

> [!TIP]
> **A label showing 237 bugs doesn't mean 237 are available.** Try **Swarms → Check recruits**.
> Bugs can be fighting, reserved, in another group or needed as defenders. For roaming bugs, ask an admin to check **Include wanderers**.

Every recruit and stop needs live visibility. Remote orders require a separate grant.
One player order can run per source team across all players, rules and surfaces. **Recall and cancellation keep the shared cooldown.**

<details>
<summary><strong>Read the map preview</strong> · recruitment, destinations and blocked stops</summary>

| Preview | Meaning |
| --- | --- |
| Cyan rings | Recruitment area and up to 32 candidate bugs. |
| Dashed lines | Stops in selection order. Factorio determines the actual walking path. |
| Gold ring | Destination or combat radius. Smaller Move and Patrol squads need to get closer. |
| Red ring | The stop looks obstructed for the largest candidate. Try nearby open ground. |

A clear stop can still be unreachable. Check for a way out of the starting area and a crossing wide enough for the squad.

</details>

### Follow an active order

Open **Overview → View active order** or **Orders** for progress, detached bugs and the destination.
**Activity** keeps your last five results on this team. A queued order can still lose recruits before departure.

| Control | What happens |
| --- | --- |
| **Map pin** | Marks one charted destination for you. Turn the guide line off in **My map** to keep just the pin. |
| **View target** | Centres the map on the destination. |
| **Follow swarm** | Follows a visible member while the rule and your Factorio permissions allow remote view. |
| **Reinforce** | Requests replacements after losses, within the remaining budget. |
| **Recall swarm** | Requests a return home. |
| **Cancel order** | Releases the bugs where they are, if permitted. |

Survivors try to return after the last stop. Escort requests a return if you disconnect, change surface or move out of range.

<details>
<summary><strong>Travel limits, route guidance and reinforcements</strong></summary>

- With Bug API 1.4.0 or later, Move, Attack, Defend, Gather and Patrol allow two to five minutes per approach based on distance and the slowest unit type. The timer is a **limit**. Time at a stop begins on arrival. The whole mission, including the return, has a separate limit of just under an hour.
- The guide line can show up to two charted turns on the current leg. A blue circle shows the guard area for Defend or Escort. Unpin the destination if it overlaps a name on the minimap.
- The sender or an authorised admin can request reinforcements when enabled. The search checks for matching, visible units within 16 tiles of the survivors. Check how many actually joined.
- If a squad stops, check the reported stop, lap and arrival count. The movement indicator follows the centre of the group, so some members may still be moving. With Bug API 1.3.1 or later, a squad can continue after losing members if it still meets the rule's limits.

</details>

## On the map

The **hotbar shortcut** opens the panel. The **remote map toolbar button** changes your personal overlay.
Hiding it leaves teammates' preferences, terrain discovery, refresh and normal Factorio blips intact.

| Map button | Action |
| --- | --- |
| **Click** | Show or hide your overlay. A crossed-out biter means hidden. |
| **Right-click** | Open **My map**. Personal changes save immediately for your current team. |
| **Shift-click** | Show the overlay and cycle through the allowed label styles. |

[![Remote view with the map toggle beside the surface list, the hotbar shortcut below and separate Attack, Defend and Patrol markers](docs/images/map-orders.png)](docs/images/map-orders.png)

**Red target** · Attack &nbsp; **Blue shield** · Defend &nbsp; **Yellow arrows** · Patrol &nbsp; **Grey pause** · Idle

An order icon appears when you can see and command the group. In remote view, the rule must also allow remote orders.
**Idle** means you have no visible Bug Manager mission for that group. Factorio may still be moving it.

### Personal map controls

| Goal | Change in **My map** |
| --- | --- |
| Keep the map quiet | Choose **Counts only** and **Minimum group size → 10+**. Choose **Icons only** for no text. |
| See more as you zoom in | **Automatic by zoom** moves from icons to counts to team labels. Crowded groups can lose a line or fall back to icons. |
| Shorten detailed labels | **First line only** hides the unit breakdown. **Follow team preset** restores the team style. |
| Hide one team | Pick a **Source team** and untick **Show this team's markers on my map**. |
| See active missions | Use **Mission filter**. **All groups with status icons** includes idle groups. **Hide order icons** keeps plain markers. |
| Adjust readability | Set marker size to 75–125% and opacity to 50–100% when allowed. **Show travel arrows** estimates direction between updates when the group count stays the same. |

A type or mission filter matches the group if any member qualifies. **The count still covers the whole group.**
Minimum size applies to mobile bugs. Team limits can restrict personal settings or hide counts.
**Reset my filters and labels** restores the team's defaults without changing your visibility switch.

### Find a swarm

Open **Swarms** on the surface you want to inspect. Search by team, map name, nickname or group number.
Filter by bug family, named groups or active orders. Select a result for its composition, distance and last coordinates.

- **Locate group** centres the map and circles a visible marker for three seconds. Live viewing still needs normal Factorio visibility.
- **Save a nickname** for up to 32 groups. Clear it to restore the team label. A split or merge can create a new group number.
- **Check recruits** estimates how many can join. **Start here** centres the search on that location, so eligible neighbours may join too. Review before sending.

## Administration

Open **Bug Manager → Administration**. Use **Back to player controls** to return to your personal panel.

| Section | What you manage |
| --- | --- |
| **Sharing** | [Rules and direction](#set-up-team-sharing), team access and an online player's permissions in their current view. |
| **Swarms** | [Orders](#grant-access), [traitor transfers](#move-a-stuck-bug-to-a-hostile-team), [navigation](#navigation-profiles), [combat](#combat-profiles) and [colonies](#manage-a-team-and-surface). |
| **Map** | [Team display](#make-a-busy-map-readable), marker limits, source filters and names. |
| **Server** | [Performance, diagnostics](#multiplayer-and-upgrades) and recent activity. |

### Grant access

**Administration → Swarms → Swarm orders → Edit selected rule**

1. Choose friendly teams or teams with a mutual ceasefire. For **Swarm → Builders**, allow **Builders** to command **Swarm**.
2. Tick the permitted commands. Clear **Admins only** for ordinary players. Leave **Player names** blank for the permitted team or enter exact names separated by commas.
3. Enable **Allow remote view** separately if players should give orders from the map. Review limits and click **Apply**.
4. In **Sharing**, use **Check a player's access** to inspect an online player's current view without changing their permissions.

**Default limits** · 10 bugs · 256 tiles · 30 seconds per stop · 120 seconds shared cooldown

The first matching grant on the surface determines access and limits. Replacing or disabling that rule stops its order.
Cooldowns survive restarts. Duplicating a rule leaves order and traitor access off.

<details>
<summary><strong>Recruitment, limits and command presets</strong></summary>

- **Use preset** fills commands. Copying another rule's limits leaves directions and player access separate. Blank command limits inherit the rule defaults.
- **Include wanderers** admits solo wander commands, including ones a script can imitate. Existing groups and reservations stay protected. Bug API checks up to 256 nearby units. Try the edge of a crowded group.
- For modded units, enable the rule's unit override and check **Units → Include prototypes**. Keep the total to 64 types. Review non-bug units such as modded soldiers.
- Set a longer **Player cooldown** to give teammates a turn. Adjust patrol laps, retries, defenders and the surviving percentage that triggers retreat. **Performance** controls server capacity for player orders and nest guards.
- **Cautious**, **Normal** and **Aggressive** use Attack radii of 8, 12 and 18 tiles. The corresponding Defend and Escort radii are 4, 8 and 14. **Guard radius** and **Escort follow distance** accept 3–24 tiles. Escort updates after 8 tiles by default, at most once every two seconds.
- A replacement budget of zero disables reinforcements. Manual or automatic replacements cannot exceed the original group size.
- **Allow cancellation** lets the sender or an authorised admin release the swarm. **Let teammates cancel orders** extends cancellation to teammates authorised for that command. Recall and reinforcement access stay separate.
- **Recall all swarms** requests returns for active groups, including guards and settlers, and cancels scheduled orders. Confirm only if you intend to affect all those groups. Cooldowns remain.

</details>

### Navigation profiles

**Administration → Swarms → Navigation** · Choose the team that owns the bugs. Clicking a profile saves it for new orders from all authorised teams. Existing missions, Escort and return trips keep their usual movement.

| Profile | Use | Bug API |
| --- | --- | --- |
| **Native** | Default movement with standard recovery. | 1.3.0+ |
| **Adaptive** | Check short detours against each unit type near the goal. | 1.5.0+ |
| **Wide** | Look for extra space first, then try ordinary clearance. | 1.5.0+ |
| **Regional** | Plan longer crossings and check the path ahead. | 1.6.0+ |
| **Column** | Send the nearest ranks first, in waves. | 1.7.0+ |
| **Front** | Spread departures across the direction of travel. | 1.7.0+ |
| **Route memory** | Recheck nearby routes and avoid recent danger in charted areas. | 1.9.0+ |

All alternatives to Native are experimental. Column and Front can divide more than 25 bugs travelling at least 32 tiles into up to four squads on the first leg. They regroup and share one order and cooldown. Staggered departures can take longer.

**Use native for all teams** temporarily overrides saved choices. **Restore team profiles** brings supported choices back.
Unavailable navigation profiles fall back to Native.

### Combat profiles

**Administration → Swarms → Combat** · Requires Bug API 1.8.0 or later.

Choose the source team and behaviour, then **Review changes → Apply to team**.
This affects future orders. It grants no additional access.

- **Attack** can prioritise particular targets. Targeting blocking hostile walls requires separate permission.
- **Defend** favours approaching threats. **Escort** favours enemies near the protected position.
- **Retreat** can depend on threat per surviving bug. Loss limits and timers still apply.
- **Replacements** can follow the existing grant, require manual requests or be disabled.

Choose **Native** for ordinary area attacks or if the installed API lacks a saved combat feature.
Factorio resumes control on release. Keep friendship mutual if the teams should remain peaceful.

### Manage a team and surface

**Administration → Swarms → Teams** · Select the team, surface and mode. Review the proposed changes before applying.
These features start off and are configured independently of sharing.

| Mode | What changes | Important limit |
| --- | --- | --- |
| **Evolution** | Set bounds, growth, tapering and rates for pollution or nest loss. Leave **Start %** blank to keep the current value within bounds. | Writes actual evolution for this team and surface. Other controllers can overwrite one another. |
| **Expansion** | Centre remote view on an existing nest and choose **Use view**, or enter coordinates. Set spacing, recruits, population and minimum conditions. | A successful expedition consumes one settler. Factorio's own expansion continues. |
| **Nest defence** | Recruit local guards after hostile damage. Set radius, size, duration and how many defenders stay behind. | Shares the source team's cooldown with player orders. |

**Hold steady** and **Slow growth** adjust evolution rates. **Small trips** and **Regular trips** adjust expansion intervals and group sizes.
Copy settings between profiles of the same kind, then check location and bounds. Copied evolution settings leave the starting value blank.

**Reload** discards unsaved edits. **Stop** ends the selected mode. Stopping expansion cancels pending settlement.
Existing nests and current evolution remain.

## Move a stuck bug to a hostile team

> [!WARNING]
> **A confirmed traitor transfer is permanent.** The bugs may fight back or survive. Disabling the rule or removing the mod leaves them on their new team.

1. Stand near the bugs or, if permitted, centre remote view on them and zoom in. You need live visibility of every selected bug.
2. Clear your cursor, open **Overview → Mark a traitor** and click one bug or drag around several from the same team.
3. Check the count and destination, then confirm or cancel. **Q** puts the picker away by default. Changing view or surface cancels selection.

<details>
<summary><strong>Admin setup</strong> · direction, destination, range and remote access</summary>

Open **Sharing rules → Edit → Traitors**. Choose who can act and whose units they can move.
For an allied **enemy → player** rule, allow **player** to mark **enemy** units and choose the separate **traitor** destination.
One-way sharing is sufficient. Review reverse access separately on two-way rules.

| Setting | Effect |
| --- | --- |
| Destination | Bug Manager creates **traitor** on first confirmed use and protects an unrelated team with that name. The built-in **enemy** destination must be hostile to the acting team and different from the source. |
| Range, count and cooldown | Defaults of 16 tiles, 10 units and 5 seconds per player. Ranges of 1–128 tiles, 1–50 units and 0–3,600 seconds. |
| Player access | Restrict to admins on the permitted team or enter up to 64 exact player names separated by commas. Order permissions are independent. |
| Allow remote view | Off by default. Range starts at the centre of the view. Nearby and remote actions share a cooldown. |
| Other units too | Allows eligible modded units. Check filters before including soldiers, fish or other creatures. |

The first matching grant for each unit sets its limits. One reserved or invalid unit blocks the entire transfer.
A ceasefire with the destination also blocks it. If tracking changes during selection, reopen the panel and select again.
The server logs confirmed transfers. Review and re-enable affected grants after a team merge.

</details>

## Make a busy map readable

**Administration → Map → Team display** affects the receiving team.
**Personal options** can allow labels and filters, filters alone or the team view only. Everyone can still hide their own overlay.

| Preset | Map detail |
| --- | --- |
| **Server settings** | Use the grouping and label options from **Settings → Mod settings → Map**. |
| **Minimal** | Icons only, with a lower marker cap. |
| **Balanced** | Name and count. Open **Swarms** for composition. |
| **Detailed** | A second line with up to three unit types by count and a remainder. |
| **Individual** | One marker per unit within the cap. No grouped entries in **Swarms**. |

Balanced and Detailed reduce text at lower zoom. Saves using the former per-unit Detailed setting keep it under Individual.

<details>
<summary><strong>Examples</strong> · names, colours, marker budgets and nest priority</summary>

- **Rename a source.** Open **Map → Sources**, enter a **Map name** and click **Apply name**. The label might read **Fox Swarm: 237 bugs**. Clear the name to use the team name again. Each receiving team can set a prefix and colour such as `#FFD166` with **Apply label style**.
- **Keep scouts visible.** Set **Minimum bugs for an icon** to 1 and **Minimum bugs for a label** to 10. Both default to 1 and apply only to mobile bugs.
- **Cap clutter.** Set **Team cap** to 0 for automatic. With a server cap of 32 and team cap of 16, Balanced allows 16 markers per surface and Minimal allows eight. Personal filters cannot raise the team limit.
- **Reserve nest slots.** Enable spawner tracking and **Show tracked nests**. With four reserved slots, up to four eligible nest markers get priority. Unused slots go to the largest remaining groups. Discovery and refresh continue beyond the cap.
- **Limit a rule.** Use the **Units** or **Surfaces** override to include or exclude prototypes, planets, space platforms or sandbox surfaces.

</details>

## Troubleshooting

| Symptom | First thing to check |
| --- | --- |
| I see blips but no labels | Toggle the map biter, then right-click for filters. Check **Show bug markers**, team caps and the active rule for this surface. |
| Swarms is empty | Clear the search and check the current surface. Individual markers have no group list. |
| My map looks stale | Check **Last update**. An admin can inspect `/bug-map status` and queue `/bug-map refresh` while tracking runs. |
| Orders or Mark a traitor is missing | Try `/bug-map reset-ui`. Check rule direction, player names, **Admins only**, live visibility and the separate remote grant. |
| Bugs won't join or leave early | Try a larger idle group away from combat. Check **Include wanderers**, the minimum squad, defenders left behind and modded unit filters. |
| Bugs stop on the way | Check **Orders** for the failed stop. Try a clearer exit, smaller squad or closer destination. |
| Orders are paused | Open **Administration → Server → Diagnostics**. Check versions and choose **Check Bug API again** once compatible. |

If a loaded API stops responding, tracking can continue while new orders pause. Existing references and cooldowns remain.
An order may finish during the interruption. A missing required mod or startup failure needs a matching installation or backup.

## Multiplayer and upgrades

**Before updating**, apply open edits and back up the save with its exact mod versions. Test a copy first.
When upgrading from 1.3.x, add Bug API on the server and all clients. To roll back, restore the original save and matching mods together.

Upgrades preserve sharing rules, names, personal settings and player-created tags. Older team-wide Bug Manager tags become personal overlays.
Older panels close, unsaved drafts are discarded and interrupted tracking restarts.

### Commands

| Command | Access and effect |
| --- | --- |
| `/bug-map reset-ui` | Any player · Open or centre your panel. |
| `/bug-map config` | In game · Admins open sharing rules. Other players open their personal panel. |
| `/bug-map status` | Admin · Inspect tracking and processing. |
| `/bug-map refresh` | Admin · Queue a fresh pass while tracking is enabled. |
| `/bug-map on` | Admin · Start tracking. |
| `/bug-map off` | Admin · Stop tracking, player orders and nest defence. Remove Bug Manager markers. Evolution and expansion continue. |
| `/bug-map clear` | Admin · Also stop managed profiles before removal. |

**Uninstalling** · Run `/bug-map clear`, check for errors, save, stop the server and remove Bug Manager.
Keep Bug API if another mod uses it. Discovered terrain remains.

<details>
<summary><strong>Performance and test coverage</strong> · Factorio 2.1.25</summary>

For a busy server, try **Settings → Mod settings → Map → Performance preset → Low load**.
Diagnostics separates Bug Manager orders from Bug API totals across all mods. A dash means a counter is unavailable.

- Two connected clients on base and a 91-mod dedicated server exercised independent overlays, revoked access and simultaneous confirmations through scripted interface events. Only one order started. On base, reconnecting preserved personal visibility and the shared cooldown.
- A separate 91-mod session covered all six commands. Upgrade checks covered 40 archived Bug Manager versions.
- A controlled 91-mod server tracked 12,000 units with 2,400 assigned to 24 holding orders for 20 minutes of game time. Stopping cleared orders, reservations and markers. No clients were connected during that test. Performance on an established factory will vary.

</details>

## Working with the source

For a development install, copy [`friendly-bug-map/`](friendly-bug-map/) into Factorio's `mods/` folder alongside Bug API.
Use one copy and keep the internal name so saves recognise it. For translations, copy the [English locale](friendly-bug-map/locale/en/) into `locale/<language-code>/`. Translate values after `=` and preserve keys and placeholders such as `__1__`.

[Report a problem](https://mods.factorio.com/mod/friendly-bug-map/discussion) with the Factorio and mod versions, game mode, steps to reproduce and exact error. Remove private server details before sharing logs.

## Reuse and credit

Created by **Killerdash117** · [Bug API for developers](https://github.com/Killerdash445/BUG-API) · [Back to start](#start-here)

Use, adapt or publish a fork under the [MIT licence](LICENSE). Keep the copyright and permission notices with copies or substantial portions of the code. A link back to [Bug Manager](https://github.com/Killerdash445/Bug-Manager) is appreciated.
