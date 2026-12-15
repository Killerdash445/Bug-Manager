<h1 align="center">
  <img src="docs/images/bug-manager-banner.jpg" width="100%" alt="Bug Manager">
</h1>

<p align="center">
  <strong>Follow a whole swarm with one map marker.</strong><br>
  See where your friendly bugs are heading, count them at a glance and share the terrain they uncover.
</p>

<p align="center">
  <a href="friendly-bug-map/info.json">Source version <strong>1.3.15</strong></a>
  &nbsp;·&nbsp; Factorio <strong>2.1</strong> (tested on <strong>2.1.25</strong>)
  &nbsp;·&nbsp; <a href="LICENSE">MIT license</a>
</p>

<p align="center">
  <strong><a href="https://mods.factorio.com/mod/friendly-bug-map">Install from the Mod Portal</a></strong>
  &nbsp;·&nbsp; <a href="#on-the-map">Player controls</a>
  &nbsp;·&nbsp; <a href="#set-up-team-sharing">Admin setup</a>
  &nbsp;·&nbsp; <a href="#multiplayer-and-upgrades">Server guide</a>
  &nbsp;·&nbsp; <a href="friendly-bug-map/changelog.txt">Changelog</a>
</p>

## On the map

Every player can open **Bug Manager** beside the hotbar. Pin it from the shortcut bar’s **⋮** menu or type `/bug-map config`. Admins manage sharing rules and team display settings. Other players see the group finder and any actions their team can use.

A group labelled **Fox Swarm: 237 bugs** shows where those bugs were last seen together. The marker follows them as tracking updates. Tracking leaves the swarm’s orders alone. Nearby groups can show single-line labels on opposite sides of their map positions. At distant zoom levels, dense labels can still overlap.

**Show or hide your swarm details.** Use **Hide details on my map** in the panel or click the biter in the shared mod toolbar during remote view. A **plain biter** means icons, names and counts are on. A **crossed-out biter** means they’re hidden on your map. Your choice survives reconnects. Teammates keep their own views, and discovery, map refresh and ordinary Factorio blips continue.

**Find a group.** Type `/bug-map reset-ui` to open or centre your marker panel. Under **Find a group**, search by source team or its custom map name. Select a result to see the coordinates. Click **Locate group** to centre remote view on its last known charted position. Results follow the surface you’re viewing. Zoomed-in live viewing still needs normal Factorio visibility.

<p align="center">
  <a href="docs/images/group-search.png"><img src="docs/images/group-search.png" width="900" alt="The group finder on panel-test, with Fox Swarm selected and Locate group beside it"></a><br>
  <em>The group finder lists larger swarms first. On the minimap, the two labels sit on separate lines.</em>
</p>

## Set up team sharing

> [!TIP]
> **Just installed?** The rule list starts empty. Choose two teams that already exist in your save. One owns the bugs and the other receives their map information.

1. **Open the panel as an admin.** Click **Bug Manager** beside the hotbar and choose **Add first sharing rule**. You can also open **Sharing rules** with `/bug-map config`.
2. **Choose a direction.** For **Swarm → Builders**, set **Source force** to *Swarm* and **Receiving force** to *Builders*. Builders will receive information from Swarm’s eligible bugs. Tick **Share in both directions** to share the other way as well.
3. **Choose the outputs.** Enable any combination below, check the direction and radius in the preview, then click **Apply**. Use **Sharing rules → Add rule** to track another team.

| Rule output | What Builders sees in this example |
| --- | --- |
| **Show markers** | Icons and labels for Swarm’s eligible bugs. |
| **Discover terrain** | New terrain around those bugs, which stays charted after they leave. |
| **Refresh discovered terrain** | Periodic updates around those bugs in chunks Builders has already charted. |

<p align="center">
  <a href="docs/images/sharing-rule.png"><img src="docs/images/sharing-rule.png" width="900" alt="The sharing-rule editor showing two forces, three map outputs and a 16-tile radius"></a><br>
  <em>The preview above Apply shows the teams, sharing direction, outputs and radius.</em>
</p>

### Move a stuck bug to a hostile team

**For players** — Stand near the bugs and clear your cursor. Open **Bug Manager** and choose **Mark a traitor**. Admins can find it on **My map**. Click one bug or drag around several from the same team. Check the selection and destination, then confirm. Clear the cursor (default **Q**) to stop selecting, or choose **Cancel** in the confirmation.

**Remote view (in development)** — With **Allow remote view** enabled, centre the camera on the bugs, zoom in until you can see them live and use **Mark a traitor** there. Keep the group within range of the centre of the view until you confirm. A last-known marker alone is insufficient. Changing views or surfaces cancels the selection.

The transfer is permanent. Your defences can attack the selected bugs and the bugs can attack your team. Factorio decides what happens in combat. Disabling the rule or removing the mod leaves transferred units on their new team.

**For admins** — Access starts off. In **Sharing rules → Edit → Traitors**, tick the line naming the team that may act and the team whose units it may move. For an allied **enemy → player** rule, choose **player can mark enemy units as traitors** and the separate **traitor** destination. One-way sharing is enough. Two-way rules have an independent reverse permission.

| Setting | How it works |
| --- | --- |
| Destination | Bug Manager creates **traitor** on the first confirmed transfer. A team already using that name is protected. The built-in **enemy** destination must be hostile to the acting team and different from the source. |
| Range, units, wait | Defaults to 16 tiles, 10 units and 5 seconds per player. Choose 1–128 tiles, 1–50 units and 0–3,600 seconds. |
| Admins only | Restricts the action to admins on the permitted team. |
| Allow remote view (in development) | Off by default. Applies to the permitted directions of this rule. Remote range starts at the centre of the view. Nearby and remote selections share a cooldown. |
| Other units too | Allows eligible modded units alongside vanilla biters and spitters. Review the rule’s filters for soldiers, fish or other creatures first. |

All selected units must be in live view and pass the same permission, surface and unit filters. The first matching grant in rule order sets the limits. If the selection becomes invalid before confirmation, the whole transfer is cancelled. Transfers are logged on the server. A ceasefire before confirmation blocks the transfer. If a source, receiver or destination merges, an admin must review and re-enable affected grants.

### Make a busy map readable

- **Name or filter a source.** Open **Sources** in the admin panel. Choose a source, enter a **Map name** and click **Apply name**. Apply a blank name to restore the team name. These choices affect everyone on the receiving team.
- **Choose a preset under Team display.** **Minimal** shows an icon and ×12. **Balanced** shows the swarm name and family totals, such as 8 biters and 4 spitters. **Detailed** adds a second line listing up to three unit types by count, with a remainder for the rest. **Individual** gives each unit its own marker. Saves using the former Detailed preset keep that view under Individual.
- **Keep scouts visible and text sparse.** Set **Show bug icons from** to 1 and **Show bug labels from** to 10. A group of nine keeps its icon and exact finder count. Individual units count as one. Both thresholds default to 1 and apply only to mobile bugs.
- **Keep nests on a crowded map.** Set **Reserved nest slots** and click **Apply marker limits**. With a cap of 32 and four reserved slots, up to four eligible nest markers get priority on each surface. Unused slots go to the largest remaining groups. The default reservation is zero. Discovery and refresh continue beyond the display limits.
- **Distinguish sources.** Select a source and set a short prefix such as **N** and a label colour such as `#FFD166`. Click **Apply label style**. Clear the fields to restore the defaults. Each receiving team has its own styles.
- **Narrow one rule.** Open **Units** or **Surfaces** and enable the relevant override to choose creatures or surfaces for that rule. You can include modded units, exclude a soldier prototype, or skip space platforms and sandbox surfaces. For nest icons, enable both spawner tracking in the rule or map defaults and **Show tracked nests** for the receiving team.

## Multiplayer and upgrades

Install **Bug Manager** from Factorio’s mod browser and use matching game and mod versions on the server and joining clients. **Base Factorio 2.1 is the only requirement.** With optional **Informatron 0.5.0 or later**, press **I** (default) and select **Bug Manager**. Open **My map** for the toolbar icons or **Marker styles** for a worked example of thresholds, nest slots and colour. [Preview the in-game guide](docs/images/informatron-guide.png).

<details>
<summary><strong>Missing a swarm or seeing an old position?</strong></summary>

- **Ordinary blips but no labels.** Check the biter button in remote view, then read your status in `/bug-map reset-ui`. An admin can check the server’s **Show bug markers** switch, the receiving team’s source filter and whether an active rule shares markers on this surface. A rule referencing a missing team waits until that team exists or the rule is edited.
- **An empty group finder.** Check the viewed surface and clear the search. Individual-marker mode has no grouped entries to locate. The panel reports when the marker limit hides groups.
- **A position that looks old.** Check **Last update** in the panel. An admin can inspect `/bug-map status` and use `/bug-map refresh` to queue a pass. If tracking is stopped, resume it with `/bug-map on`.

</details>

<details>
<summary><strong>Updating an existing save or removing the mod</strong></summary>

Apply any open rule edits, back up the save and install the same mod version on the server and clients. Loading the save upgrades tracking automatically. Sharing rules, custom names, personal display choices and player-created tags carry forward. Upgrades from the older team-wide marker system remove its tags and use personal overlays. Upgrading closes older panels and clears unsaved editor drafts. It removes detached Bug Manager labels and restarts unfinished tracking work. Open the new panel with the hotbar shortcut or `/bug-map reset-ui`.

To pause tracking for everyone and remove Bug Manager’s markers, use `/bug-map off`. Before uninstalling, run `/bug-map clear`, save the game, stop the server and remove the mod. Discovered terrain remains on the map.

</details>

<details>
<summary><strong>Testing and performance</strong></summary>

**1.3.15** passed direct upgrades and restarts from 22 earlier releases on Factorio 2.1.25. An 80-mod dedicated server also upgraded from 1.3.14 and restarted. One graphical client tested the interface and all eight Informatron pages in that modpack before the final fix for 1.0.0 saves. Separate base-game tests covered permission changes and single and group transfers. Simultaneous players, transfers of third-party units and sustained production load remain untested.

**1.3.14 performance comparison**

With 2,503 tracked bugs, the largest saving was on the map where two teams received grouped markers. For less frequent updates, choose **Settings → Mod settings → Map → Performance preset → Low load**.

| Marker mode | Receiving teams | 1.3.13 | 1.3.14 |
| --- | ---: | ---: | ---: |
| Grouped | 1 | 0.366 ms/tick | 0.241 ms/tick |
| Grouped | 2 | 0.475 ms/tick | 0.260 ms/tick |
| Individual | 2 | 0.398 ms/tick | 0.238 ms/tick |

Each value is the median of three alternating 600-tick run averages on the same save, using base Factorio **2.1.25** and Bug Manager. These measure script update time. Frame rate and sustained performance on a live modded server can differ.

</details>

## Working with the source

For a development copy, place the `friendly-bug-map/` directory in Factorio’s `mods/` directory and load one copy of the mod. Keep the internal name `friendly-bug-map` so existing saves recognise it. [Browse the Lua source](friendly-bug-map/) · [Version and dependencies](friendly-bug-map/info.json)

To contribute a translation, copy the English locale files to `locale/<language-code>/` inside the mod. Translate the values after `=` and preserve the keys and placeholders such as `__1__`. [English locale files](friendly-bug-map/locale/en/)

Created by **Killerdash117**.
