<h1 align="center">
  <img src="docs/images/bug-manager-banner.png" width="100%" alt="Bug Manager">
</h1>

<p align="center">
  <strong>Follow friendly swarms, share the terrain they explore and send them on temporary missions.</strong><br>
  Players control their own maps. Admins choose which teams share information and who can give orders.
</p>

<p align="center">
  <a href="friendly-bug-map/info.json"><strong>Bug Manager 4.0.1</strong></a> ·
  Factorio <strong>2.1.25+</strong> (2.1 series) ·
  <a href="https://mods.factorio.com/mod/bug-api"><strong>Bug API 3.0.0+ required</strong></a> ·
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
Use the same pair on every machine. Bug Manager 4.0.1 requires **Bug API 3.0.0 or later**.
Space Age is optional. See the [upgrade notes](#multiplayer-and-upgrades) before loading an existing world.

> [!IMPORTANT]
> **A new save starts with no sharing rules.** An admin must [choose which team's bugs to track](#set-up-team-sharing).
> Tracking alone leaves the bugs' orders and diplomacy unchanged. Commands, hostile transfers and colony management each need separate setup.

| I want to… | Start here |
| --- | --- |
| Open Bug Manager | Click the **biter beside the hotbar**. Pin **Bug Manager** from **⋮** if hidden. |
| Hide icons and labels just for me | Click the **biter in the remote map toolbar**. Terrain updates continue. |
| Find a particular group | **[Swarms](#find-a-swarm) → Locate group** |
| Send bugs or check a mission | **[Orders](#temporary-orders)** or **Active Orders** |
| Let a teammate issue commands | **[Administration → Swarms → Swarm orders](#grant-access)** |
| Move a stuck bug to a hostile team | **[Orders → Mark a traitor](#move-a-stuck-bug-to-a-hostile-team)** |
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

**Choose the outcome.** Bug API handles recruitment, assembly, movement, rechecks and recovery.
Factorio handles local movement and collisions. Bugs walk to the objective and can be delayed or blocked.

| Order | Your selection | How it ends |
| --- | --- | --- |
| **Priority Target** | Click one visible hostile unit, nest, turret or permitted structure. | The group follows that target. Destruction completes the objective. Losing the target or a change in diplomacy can stop it. |
| **Attack Area** | Drag a rectangle within the permitted size. | The swarm checks sections for eligible enemies and repeats empty sweeps before reporting clear. New arrivals can restart the search. |
| **Escort** | Choose a follow gap and confirm. | Guards follow your physical character, including while you use remote view. The assignment ends on dismissal, loss of access or its time limit. |

### Send a swarm

1. Open **Orders** with an empty cursor. Pick an authorised swarm. Leave **Bugs** blank for **Auto** or enter an exact count within the rule's limits.
2. Choose an objective and select the target if needed. The mod searches visible groups near the objective. To recruit from a specific place, begin in **[Swarms](#find-a-swarm) → Start here**.
3. Check the estimated recruits, destination, time limit and shared cooldown. Cyan rings mark the search radius and the positions of up to 32 potential recruits when you opened the preview. Dashed lines show a proposed approach. Bugs can move before you confirm.
4. Choose **Send order**. **Change target** revises an attack. **Q** cancels the picker before confirmation. Availability and access are checked again when you send.

> [!TIP]
> **Why does a group of 237 bugs have only 10 recruits?** The marker counts the whole group.
> The estimate in Orders samples the largest marked group on this surface. **Swarms → Check recruits** checks a particular location.
> Existing assignments, combat, solo wanderers, unit filters and reserved defenders can all reduce availability.

### Follow an active order

Open **Active Orders** and choose the source. Check who sent the swarm, its current phase,
surviving numbers, replacements, objective position, time remaining and recent activity.
An accepted order can still fail during assembly or travel.

| Control | When to use it |
| --- | --- |
| **View target** · **Follow swarm** | Locate the objective or follow a visible member when remote access allows it. |
| **Highlight route** | Emphasise this objective on your own map. Click again to remove the highlight. |
| **Reinforce** | Request eligible replacements when losses, policy and remaining budget allow. |
| **Hold here** · **Resume escort** | Pause or resume following without ending the escort. **Passive** is available at confirmation if permitted. |
| **Recall swarm** | Ask survivors to walk back. They still need a route. |
| **Cancel order** | Release the group where it is, when authorised. |

All players commanding the same source share **one active player order and one cooldown**.
Recall and cancellation leave the cooldown running. A different source has its own limit.
If a group stalls, check its result and choose a nearer group or a clearer approach.

## On the map

The **hotbar shortcut** opens the panel. The **remote map toolbar button** changes your personal overlay.
Hiding it leaves teammates' preferences, terrain discovery, refresh and normal Factorio blips intact.

| Map button | Action |
| --- | --- |
| **Click** | Show or hide your overlay. A crossed-out biter means hidden. |
| **Right-click** | Open **My Map**. Personal changes save immediately for your current team. |
| **Shift-click** | Show the overlay and cycle through the allowed label styles. |

**Tactical** adds approach lines, staging positions and search boundaries when route guides are enabled.
Use **Highlight route** to focus on a single operation. Hiding personal details also hides these guides.

An order icon appears when you can see and command the group. In remote view, the rule must also allow remote orders.
**Idle** means you have no visible Bug Manager mission for that group. Factorio may still be moving it.

### Personal map controls

| Goal | Change in **My Map** |
| --- | --- |
| Keep the map quiet | Choose **Counts only** and **Minimum group size → 10+**. Choose **Icons only** for no text. |
| See more as you zoom in | **Automatic by map zoom** moves from icons to counts to team labels. Crowded groups can lose a line or fall back to icons. |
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

**New rule defaults** · 1–10 bugs · 24-tile recruitment radius · 256-tile range · 180-second time limit · 120-second shared cooldown

The first matching grant on this surface sets access and limits. A sharing rule alone grants no command rights.
Replacing or disabling the rule can end its active order. Duplicating a rule leaves both orders and transfers off.

<details>
<summary><strong>Advanced settings</strong> · recruitment, intelligence, targets and escorts</summary>

**Use preset** selects Escort only, both attacks or all three objectives. Review the direction and players separately.
Expand **Advanced settings** to edit one section at a time. Resetting a section keeps the rest of the draft.

| Page | Decisions |
| --- | --- |
| **Recruitment and withdrawal** | Set the search radius, extra player cooldown, retreat threshold, refill delay and total replacements. Zero replacements disables refills. Return on success requests the walk home. |
| **Intelligence and movement** | Start with **Coordinated**. Basic checks less often. Tactical and Strategic check more enemies. Custom exposes the decision interval, scan limit, alternative approaches and assembly threshold. |
| **Combat and targeting** | Set maximum area width and height, pursuit distance, clear interval and target weights. Zero excludes that target category. Charted transit still requires live coverage to search a section. |
| **Escort options** | Set the maximum follow gap, passive mode, hold permission and grace period after disconnect, death or changing surface. Zero grace releases the escort. |
| **Limits by order** | Override the size and cooldown for a specific objective. Blank fields inherit the rule. |

**Include wanderers** admits solo wander commands, including ones a script can imitate. Existing groups and reservations stay protected. Searches sample up to 256 units. For modded bugs, enable the unit override and enter their internal names under **Units → Include prototypes**. A rule supports up to 64 recruitable types.

**Allow cancellation** lets the sender or an authorised admin release the swarm. **Team cancellation** extends this to authorised teammates. **Recall all swarms** affects other teams, guards and settlers too.

</details>

### Navigation profiles

In **Administration → Swarms → Navigation**, select the team that owns the bugs.
**Native** uses Factorio pathfinding. **Adaptive** and **Wide** try short detours.
**Regional** considers longer crossings. **Route memory** reuses recent observations about approaches and danger.
**Column** and **Front** organise departures. Exact spacing depends on the unit types, terrain and available room.

For a busy server start with Native. Regional planning and route memory are experimental and can cost more.
**Use native for all teams** keeps the saved profiles for later. Changes apply to new orders.

### Combat profiles

In **Administration → Swarms → Combat**, choose the source team. Select priorities for attacks
and escorts, behaviour, retreat risk and replacement preferences. Review and apply.
These settings cannot increase the sharing rule's replacement budget.
Attacking walls requires explicit permission and eligible hostile walls in the selected area.
Factorio still handles collisions and combat. Other mods can change or interrupt orders.

### Manage a team and surface

**Administration → Swarms → Colonies** · Select the team, surface and mode. Review the proposed changes before applying.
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
2. Clear your cursor, open **Orders → Mark a traitor** and click one bug or drag around several from the same team.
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
| **Tactical** | Detailed groups with objective status and optional route overlays. Up to 96 markers per surface. |
| **Individual** | One marker per unit within the cap. No grouped entries in **Swarms**. |

Automatic zoom reduces text in Balanced, Detailed and Tactical. Saves using the former per-unit Detailed setting keep it under Individual.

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
| My Map looks stale | Check **Last update**. An admin can inspect `/bug-map status` and queue `/bug-map refresh` while tracking runs. |
| Orders or Mark a traitor is missing | Try `/bug-map reset-ui`. Check rule direction, player names, **Admins only**, live visibility and the separate remote grant. |
| Bugs won't join or leave early | Try a larger idle group away from combat. Check **Include wanderers**, the minimum squad, defenders left behind and modded unit filters. |
| Bugs stop on the way | Check **Active Orders** for the latest result. Try a clearer exit, smaller squad or closer destination. |
| Orders are paused | Open **Administration → Server → Diagnostics**. Check versions and choose **Check Bug API again** once compatible. |

If a loaded API stops responding, tracking can continue while new orders pause. Existing references and cooldowns remain.
An order may finish during the interruption. A missing required mod or startup failure needs a matching installation or backup.

## Multiplayer and upgrades

**Before updating**, apply open edits and back up the save with its exact mod versions. Test a copy first.
Update Bug API to **3.0.0 or later** alongside Manager **4.0.1** on every machine.
Review **Orders** on each rule. Existing escort access carries over. Older Attack grants do not enable Priority Target or Attack Area.
Supported older orders can finish, but new orders use the three objectives. To roll back, restore the original save and matching mods together.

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

### Server performance

For a busy server, try **Settings → Mod settings → Map → Performance preset → Low load**.
Reduce simultaneous assignments under **Administration → Server → Performance** or choose a lighter decision profile per rule.
**Diagnostics** separates Bug Manager's activity from Bug API totals across installed mods.
A dash means a counter is unavailable. Test your actual save before increasing limits.

## Working with the source

For a development install, copy [`friendly-bug-map/`](friendly-bug-map/) into Factorio's `mods/` folder alongside Bug API.
Use one copy and keep the internal name so saves recognise it. For translations, copy the [English locale](friendly-bug-map/locale/en/) into `locale/<language-code>/`. Translate values after `=` and preserve keys and placeholders such as `__1__`.

[Report a problem](https://mods.factorio.com/mod/friendly-bug-map/discussion) with the Factorio and mod versions, game mode, steps to reproduce and exact error. Remove private server details before sharing logs.

## Reuse and credit

Created by **Killerdash117** · [Bug API for developers](https://github.com/Killerdash445/BUG-API) · [Back to start](#start-here)

Use, adapt or publish a fork under the [MIT licence](LICENSE). Keep the copyright and permission notices with copies or substantial portions of the code. A link back to [Bug Manager](https://github.com/Killerdash445/Bug-Manager) is appreciated.
