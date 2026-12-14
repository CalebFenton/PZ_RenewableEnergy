"""The static check's rule for the tooltips the mod's scripts name (dev/harness/docs/static-check.md, "Plugins").

| Check | What it catches |
| --- | --- |
| `script-tooltip-figure` | A digit in any language's text of a tooltip a script names (`Tooltip =` on an item, a craftRecipe or an entity). The game draws those with getText and no arguments (InventoryItem.DoTooltipEmbedded, ISCraftRecipeInfoBox), so a figure there is a hand copy of one the code owns, and goes stale when it is retuned. An item's figures belong in the strip under its tooltip (`~_RenewableEnergy_ItemTooltip.lua`), which reads them from their owners. |
"""
import os
import re

from moddata import check

DIGIT = re.compile(r"\d")


@check
def script_tooltip_figure(mod, game, report):
    named = {}
    for path, root in mod.scripts:
        for block in root.walk():
            for value in block.all("Tooltip"):
                named.setdefault(value.value.strip(), (path, value.line))
    if not named:
        report.fail("script-tooltip-figure", __file__, None, "no script names a Tooltip")
        return
    report.saw("script tooltips", len(named))
    for language, name, path, table in mod.translation_files:
        if name != "Tooltip":
            continue
        for key, (script, line) in sorted(named.items()):
            text = table.get(key)
            if text and DIGIT.search(text):
                report.fail("script-tooltip-figure", path, None,
                            "%s %s has a figure; the game draws it without arguments (%s:%d names it): %s"
                            % (language, key, os.path.basename(script), line, text))
