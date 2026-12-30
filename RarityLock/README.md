# RarityLock

I got tired of fishing for hours just to fill in the last few Radiants in my journal, so I made this. Pick a rarity, pay more bait, and only catch that rarity.

![RarityLock in action](images/demo.gif)

It's client-side, so it works in anyone's lobby and nobody else needs it.

## How it works

Open your bait menu. There's a new row of buttons under it, one for each rarity. Click one and every fish you hook will be that rarity. Click **No lock** to go back to normal fishing.

![The bait menu with a Radiant lock on](images/menu.png)

Better rarities need better bait, and more of it:

| Lock | Weakest bait | Bait per catch | With Golden Hook |
| --- | --- | --- | --- |
| Normal | Worms | 1 | 3 |
| Shining | Leeches | 2 | 6 |
| Glistening | Minnows | 3 | 9 |
| Opulent | Squid | 4 | 12 |
| Radiant | Nautiluses | 5 | 15 |
| Alpha | Gilded Worm | 6 | 18 |

The right bait gets equipped for you and the ones that are too weak are greyed out. The counters show what you have and what you need, like `x50/15`.

Large Lure, Sparkling Lure and Double Hook still have their 25% chance to use double. Everything else except the Golden Hook gets a 10% chance while a lock is on.

If you can't use the lock, nothing bites, you don't lose any bait, and the chat tells you what's wrong.

## Unlocking a rarity

You have to earn it first. A rarity unlocks once you have 70% of it in your journal, and each area counts on its own.

So with 78% Radiant in Freshwater and 40% in Saltwater, you can lock Radiant in lakes but not in the ocean yet.

## Golden Hook

It eats three times the bait, so it gets something in return. With a lock on, every catch has a 10% chance to be a fish you're still missing in that rarity, from the water you're in. You'll know when it happens, because the fishing bar turns gold.

![Golden Hook notifications](images/notifications.png)

Golden fish come last, once you've found everything else there.

## Finishing a rarity

![Button colors](images/buttons.png)

- **Pale:** Freshwater and Saltwater are both at 100%. The Golden Hook now looks for missing Misc catches instead: trash anywhere, rain fish while it rains, and the void creature at its portal.
- **Gold:** Misc is done too. Nothing left to catch, so the lock turns itself off.

And if you ever finish every rarity everywhere, there's a little something waiting for you.

![A finished rarity](images/complete.png)

## Settings

You'll find these in the **Mods** menu:

| Setting | Default | Range |
| --- | --- | --- |
| Unlock Percent | 70 | 50 to 100 |
| Extra Bait Per Rarity | 1 | 1 to 3 |
| Double Bait Chance | 10 | 5 to 100 |
| Golden Hook Missing Chance | 10 | 0 to 20 |
| Show Bait Cost | On | On or Off |

The ranges are there to keep it fair. No free Alphas, sorry.

## Using YAAM?

It works with [YAAM](https://thunderstore.io/c/webfishing/p/VeryUnlethalCoalition/YAAM/). With Bait Auto Refill on, your bait is topped up at the shop price when you run too low for the lock. And if YAAM is set to throw back the rarity you locked, nothing bites, so you don't waste bait on it.

## Installing

Use Gale or r2modman and you're done.

By hand: get [GDWeave](https://thunderstore.io/c/webfishing/p/NotNet/GDWeave/) and [TackleBox](https://thunderstore.io/c/webfishing/p/PuppyGirl/TackleBox/), then copy `GDWeave/mods/RarityLock` from the zip into your own `GDWeave/mods` folder.

---

Images were made with a test journal. Written by CattoNamedFlea with the assistance of Claude.
