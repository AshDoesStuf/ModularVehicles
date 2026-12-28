# Redesigning the UI

Every screen can be restyled and rearranged in Studio. The scripts still build and run the UI;
your design is applied on top (`src/client/Skin.luau`).

## Get the current UI

1. Press **Play**. Open everything you want to redesign at least once: build mode and each of its
   tabs, the part picker, Garage, Settings, drive a vehicle, the program editor, and so on.
   Screens you never open are not copied.
2. Press **F2** (Studio only).
3. In Explorer, copy **ReplicatedStorage > VehicleDesign**. Press **Stop** and paste it into **StarterGui**.
4. Delete any `VehicleHUD` you put straight into StarterGui before.

## Design

All the screens overlap in the editor: untick **Enabled** on the ones you aren't working on.

You can move, resize, recolour, rename and re-parent pieces (within the same screen), change fonts
and corners, add your own frames, images and outlines, and delete a layout to place things by hand.

- **Don't remove the `SkinId` attribute.** It is how a piece is found.
- Deleting a button or label does **not** remove it from the game. To hide one, make it transparent and tiny.
- Changing **Text** or **Visible** does nothing: the scripts control those.
- In lists (parts, garage rows), style the **first** row. Extra rows copy it.
- Colours that show state (a selected tab, a warning) still come from the scripts.
- Don't move list rows (parts, garage rows) into another panel: that panel may be hidden. Move the whole list.
- **Control hints** take only their looks from the design (colours, fonts, corners). The script places them:
  the side is the third value of `add(...)` in the scripts, or `DEFAULT_SIDE` in `src/client/Hints.luau`.
- A piece you move to another panel no longer hides with its old one. Check it in every build tab.
- Name tags and markers that float over vehicles are not covered.

The driving HUD sits at the bottom middle, as low as it can without covering anything. To fix it
somewhere else, move its panel in the design and change its **X** position, anchor or Y **Scale**
(a change to the Y offset alone still counts as automatic).
The Integrity bar works the same way, and by default sits just above whatever is below it.

Control hints and the part info box move out of the way of whatever is really on screen, so you can
resize and move other panels freely. A panel counts if it has a visible background or picture.

## Later

Your design lives in the place file, not in GitHub: right-click **VehicleDesign > Save to File** for a backup.
When the game gets new UI, export again and copy over only the new pieces, not your whole design.
