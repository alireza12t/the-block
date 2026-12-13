# Manual test

About 15 to 20 minutes, on a device or simulator, run from Xcode in a Debug build. Tick each box as you go. Write down anything unclear or broken at the bottom.

Lots used below (live in the default demo):
- **B-0040**, 2021 BMW 5 Series M550i, no reserve, no Buy now. The rival always answers it.
- **C-0023**, 2023 Mazda CX-5, starts at $6,000, reserve is hidden (met at $7,500), Buy now $8,500.
- **D-0014**, 2022 Hyundai Santa Fe, no reserve, Buy now $25,500.

Setup: in Settings, set Simulated network to **Fast**. Use **Reset demo auctions** before you start. Start on an iPhone.

## 1. Launch and browse (2 min)

1. [ ] Run on an iPhone simulator. The welcome screen asks how you want to see cars. Expect Comfortable preselected and a Continue button.
2. [ ] Pick Compact, continue. Expect the inventory with big title, search field, Live 30 / Upcoming 105 / Ended 65, Filters and Ending soonest.
3. [ ] Tap Upcoming, then Ended, then Live. Expect the list to change each time and counts to stay.
4. [ ] Open Settings (gear). Switch Browsing view to Comfortable and close. Expect bigger rows with full wording.
5. [ ] Tap Ending soonest and change the sort. Expect the order to change. Set it back.

## 2. Search and filter (2 min)

6. [ ] Type `civic` in search. Expect only Civics, or "No matches" with links to other tabs.
7. [ ] Clear the search. Type `B-0040`. Expect the BMW M550i. Clear it.
8. [ ] Open Filters. Choose a body style and turn on Clean title only. Expect the live count to update, chips to show, and Filters to show a count.
9. [ ] Tap Reset in the sheet or remove the chips. Expect the full list back.

## 3. Detail (3 min)

10. [ ] Open lot B-0040. Expect photo 1 of 4, a status badge, time left and the starting bid.
11. [ ] Tap the photo arrows, then swipe. Expect the photo and the "2 / 4" counter to change.
12. [ ] Scroll. Check the grade in plain words (for example "Average, 3.0 of 5"), the condition report, the reserve block ("No reserve"), the specs and the title status.
13. [ ] Open a car with damage notes (the first Hyundai Elantra has 2). Expect the damage notes to stand out.
14. [ ] Find a car with Rebuilt or Salvage title. Expect a clear warning.
15. [ ] Tap Copy VIN. Expect "Copied".
16. [ ] Scroll to the end. Expect the selling dealership and city.

## 4. Bid flow (4 min)

17. [ ] On B-0040, tap the Bid button. Expect one sheet with the amount, a minus and plus stepper, +$100 / +$500 / +$1,000 chips, and a confirm button.
18. [ ] Tap minus at the minimum. Expect it to stop at the minimum. Tap +$500. Expect the amount to rise by $500.
19. [ ] Confirm the bid. Expect "Placing bid" for at least half a second, then a banner "Bid placed. You're winning at $X." and the bar saying you are winning.
20. [ ] Wait 4 to 10 seconds with Settings "Other bidders" on. Expect the rival to outbid you and an "You've been outbid" banner with a View button. The My bids tab gets a badge.
21. [ ] Open My bids. Expect B-0040 under Needs attention. Tap it and bid again. Expect Winning.
22. [ ] Reserve met: open C-0023 and bid $7,500 or more. Expect the reserve block to change to "Reserve met".
23. [ ] Buy now: open D-0014 and tap Buy now. Expect a confirm with the price and a warning that it is binding. Confirm. Expect the lot to end as Bought, and My bids to list it under Won.
24. [ ] Open the bought lot. Expect no bid button and no "No bids yet" next to "Bought for $25,500".

## 5. Offline and retry (3 min)

25. [ ] Settings, Testing section: turn on **Fail the next request**. Open a live lot and bid. Expect a red message "Couldn't reach the auction. Your bid wasn't placed." and a Try again button. The switch turns itself off.
26. [ ] Tap Try again. Expect the bid to go through. Check My bids has it only once.
27. [ ] Turn on **Simulate offline**. Expect an offline banner and bidding paused. The list, details and your bids still show.
28. [ ] Turn it off. Expect the banner to go and bidding to work again.
29. [ ] Set Simulated network to **Unreliable**, pull to refresh a few times. Expect an error with Retry sometimes, never a blank screen. Set it back to Fast.
30. [ ] Settings, Reset demo auctions. Expect a confirm. After it, My bids is empty and no old banner shows.

## 6. Accessibility and appearance (3 min)

31. [ ] Reduce Motion: turn it on in iOS Settings, Accessibility, Motion. Open inventory, a detail and place a bid. Expect no sliding, rolling or sweeping effects, only simple changes. Turn it off after.
32. [ ] Large text: set Display & Text Size, Larger Text to the largest accessibility size. Check inventory, a detail and the bid sheet. Expect text to wrap, not cut off, and every button still reachable.
33. [ ] Dark mode: switch to dark. Check inventory, detail, bid sheet and My bids. Expect readable text and badges.
34. [ ] VoiceOver (optional, 2 min): turn it on and swipe through one lot detail. Expect each item to read in full words (for example "Condition: Average, 3.0 of 5"), not symbols.

## 7. iPad (1 min)

35. [ ] Run on an iPad simulator, landscape. Expect the list on the left and the selected car on the right, with Inventory and My bids switch at the top.
36. [ ] Rotate to portrait. Expect the list to stay usable and a lot to open next to it or over it, without losing your place.
37. [ ] Open a bid sheet. Expect it to fit and the confirm button to be visible.

## 8. Mac (3 min)

38. [ ] Run on My Mac. Expect a window with a sidebar (Inventory, My bids), the list and the detail.
39. [ ] Resize the window narrow and wide. Expect no overlap or clipped text. Try 960 by 600.
40. [ ] Press Cmd-F. Expect the search field to take focus.
41. [ ] Use the arrow keys in the list and Return to open a lot.
42. [ ] Menu bar: Auction > Bid on Selected Lot. Expect Cmd-B shown. Press it with a live lot selected. Expect the bid sheet.
43. [ ] In the bid sheet press Return. Expect the bid to confirm. Open it again and press Escape. Expect it to close with no bid placed.
44. [ ] Press Cmd-R (Auction > Refresh). Expect the list to reload.
45. [ ] Menu: View > Comfortable / Compact switches the row style. Auction > Reset Demo Auctions asks first.
46. [ ] Cmd-comma opens Settings.

## Notes

Anything that read unclear, looked wrong or broke:

-
-
-
