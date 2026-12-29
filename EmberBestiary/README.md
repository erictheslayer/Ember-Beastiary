# Ember Bestiary 0.5.4

Shows the real health of creatures in Emberveil (1.12.1 client) and keeps a book of everything you fight. Made with Claude.

The game only gives enemy health as a percentage. This addon compares each hit with how far the percentage drops, and works out the real number. A `~` in front means it can still be more than 1% off. It gets closer with every fight.

## Sharing

- **Same party or raid:** two players with the addon swap books by themselves, a few seconds after they group up. It pauses while you fight.
- **Guild:** click **Send to guild**. Members who are online and have 0.3.0 or newer get your book.
- **Anyone else:** click **Export**, copy the text and send it. They click **Import** and paste it.

This also works between languages, because creatures are matched by their ID. If you haven't met a creature yet, its health shows up when you do.

Kills are never shared, and your own measurements are always kept. Only health you measured yourself is passed on.

Works on the English and Chinese clients. 支持简体中文客户端。

## Install

Close the game and unzip into `Interface\AddOns`, so you get `AddOns\EmberBestiary\EmberBestiary.toc`.

## Commands

- `/beast` opens or closes the book (or click the book on the minimap). `/beasts` works too
- `/beast wolf` finds every creature with wolf in its name
- `/beast sync` swaps books with your group now
- `/beast auto` turns syncing by itself on or off
- `/beast guild` sends your book to your guild
- `/beast export` and `/beast import` share the book as text
- `/beast show` turns the health on your target on or off
- `/beast tip` turns the health in the mouse-over box on or off
- `/beast bar` uses a movable bar instead of the target frame
- `/beast forget` removes your target from the book
- `/beast check` shows what the addon sees, if something looks wrong
- `/beast reset` puts the window and bar back in place

## Changelog

- **0.5.4** The open book also updates when you target a new creature or get one from another player. The version is shown at the top of the book.
- **0.5.3** The book updates while it's open. Creatures killed by someone outside your group are no longer counted when you only had them targeted.
- **0.5.1** Counts kills that were missed when the target disappeared at once, or when your group or pet landed the last hit. Creatures you only know from others show `-` instead of 0 kills.
- **0.5.0** Creatures have an ID, so English and Chinese players can swap books.
- **0.4.0** Chinese client support, with all texts in Simplified Chinese.
- **0.3.0** Swaps whole books with your group, sends to the guild, and has Export and Import.
- **0.2.0** Health is worked out more exactly and gets closer with every fight. Shares with your group. Keeps the creatures saved by 0.1.0.
- **0.1.0** First version.
