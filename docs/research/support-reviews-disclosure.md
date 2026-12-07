# Support option, review reward and disclosures

> **Correction, 2026-12-07.** Recommendation 6 is out of date: `docs/SPEC.md` section 4 and issue 10 have no external donation link and no `DONATION_URL` in v1. Support is Play Billing tips only.

Date: 2026-12-03. Status: research, not legal advice. Policy pages change often. Re-check the cited pages before the first store submission.

## Recommendation

1. **Support option (wish A).** Use Google Play Billing for any "support" that unlocks a cosmetic. Sell 2 or 3 one-time "tip" products (for example NOK 15, 39, 99). Each one unlocks the same small cosmetic, a "Supporter" scene or sticker pack. Use the Flutter `in_app_purchase` package. Make them **non-consumable** products, not consumable ones, so the unlock survives a reinstall and Play can restore it with no server of our own. Nothing functional is ever locked. On iOS later, the same design uses Apple in-app purchase with the same tier names.
2. **Do not link to Ko-fi, Buy Me a Coffee, GitHub Sponsors or Vipps from the app if the donation unlocks anything digital.** Play says an app may not lead users to a payment method other than Play Billing. Apple says the same on every storefront except the US. A cosmetic "stickers, badges, special emojis" is named by Google as digital content.
3. **Pure donation, no reward, no digital thing in return:** Google treats a tip as a peer-to-peer payment (no Play Billing needed) only if 100% goes to the creator and nothing digital is granted. A third-party platform usually keeps a fee, so "100%" is not clearly met. This is a grey zone. Safest path: put the Ko-fi, GitHub Sponsors or Vipps link on the project web page and the source repository, not in the app and not in the store listing. If the owner still wants an in-app link, ship it behind the existing config switch (`DONATION_URL`, empty by default), word it with no reward, and accept a review risk on Play and on iOS outside the US.
4. **Review reward (wish B): do not do it.** Google Play forbids rewards or incentives for ratings or reviews. Apple forbids manipulating reviews and only allows its own review prompt. The app also cannot tell whether a user reviewed. Replace it with a reward for everyone, tied to use: for example a hidden scenery unlocks after 14 days of use or after the 10th mug is marked as owned, with no mention of reviews. Ask for a review separately, once, with the official In-App Review API, after a good moment (for example the 10th mug), and never link it to the unlock.
5. **About screen (wish C):** add the disclaimer and the AI note below. No store rule requires an "AI-built" disclosure. It is an honesty choice, and a good one. Keep Moomin and Arabia names out of the app title, icon, developer name and keywords.
6. **Spec and issue 10 impact:** the spec line "Donation option, as an external link only" is compatible only for a no-reward link. Change it to: "Support: Play Billing tip products unlocking a cosmetic. Optional external link only if it gives no reward." Issue 10 can stay as written (config-driven, hidden when empty). Add that the Play release build keeps `DONATION_URL` empty until the owner decides.

## 1. Payments: donations and cosmetic unlocks

### Google Play

- Billing is required for in-app purchases of digital goods. The Payments policy says Play-distributed apps "accepting payment for access to in-app features or services, including any app functionality, digital content or goods" must use Google Play's billing system unless Section 3, 8 or 9 applies. Digital items such as "virtual currencies, extra lives, additional playtime, add-on items, characters, and avatars" are listed. A theme, scenery or sticker is the same kind of item.
- Section 3 exemptions include physical goods and "peer-to-peer payments, online auctions, and tax exempt donations". A hobby developer is not a tax-exempt charity, so the donation exemption does not fit us. Do not rely on it.
- Section 4: "apps may not lead users to a payment method other than Google Play's billing system". The help page for the policy says this includes "directly linking to a webpage that could lead to an alternate payment method". The restriction also covers store listings and buttons in the app.
- Tips: the policy FAQ says that where "100% of the tip or contribution from a user goes to the creator" and the payment "does not grant access to any digital content or services (including stickers, badges, special emojis etc.)", Google treats it as peer-to-peer and Play Billing is not required. If any condition fails, Play Billing is required.
- Result for the owner's idea: a donation page that unlocks a theme or sticker falls outside the tip rule (it grants digital content). It must go through Play Billing. A pure thank-you donation with no reward fits the tip rule only if the 100% condition holds, and a platform fee puts that in doubt.
- Sections 8 and 9 (alternative billing and external offers) exist only for enrolled developers in eligible regions (for example the EEA, with a separate programme). They need enrolment and have their own fees and rules. Not worth it for a free hobby app. Rules in the US changed after the Epic v. Google case. This was not verified here, so check the current programme pages if the owner wants it.
- Fees: Google's service fee page says developers in the 15% tier pay 15% on the first USD 1 million of yearly revenue and 30% above it. Subscriptions are 15%. Google says 99% of developers qualify for 15% or less. Check the enrolment status of the account in Play Console. A tip of NOK 39 gives roughly NOK 33 before tax.
- Merchant account: selling in-app products needs a payments profile in Play Console (tax and bank details). Google is merchant of record for Play Billing purchases. For EU consumers Google says it is "responsible for determining, charging, and remitting VAT" on digital content. The developer still reports the payout as income.

### Apple App Store (guidelines, checked 2026-12-03)

- 3.1.1: to "unlock features or functionality" you "must use in-app purchase". Own unlock mechanisms are not allowed. Also: "Apps may use in-app purchase currencies to enable customers to 'tip' the developer". So a tip jar through in-app purchase is explicitly fine.
- 3.1.1(a): external purchase links need an entitlement, except on the US storefront, where "buttons, external links, or other calls to action" are allowed without it. "In all other storefronts" apps may not include buttons or links "that direct customers to purchasing mechanisms other than in-app purchase". Some regions (including the EU) have entitlement programmes with their own terms. I could not read the regional terms. Check them before any iOS release.
- 3.2.1(vii): person-to-person gifts may skip in-app purchase if optional and 100% goes to the receiver, but "a gift that is connected to or associated at any point in time with receiving digital content or services must use in-app purchase". It is aimed at gifts between individuals, so a developer tip jar is not clearly covered.
- 3.2.1(vi) and 3.2.2(iv): nonprofits and charity fundraising rules. Not our case. Do not word the support option as a charity or fundraiser.
- Result: same as Google. A reward means in-app purchase. A reward-free link is safe on the US storefront and risky elsewhere. iOS is later, so this can wait.

### Flutter `in_app_purchase`

- Official package by flutter.dev (version 3.3.1 on pub.dev when checked). Android needs SDK 24 or higher, iOS 13 or higher.
- Use `buyNonConsumable`, listen on `purchaseStream`, then call `completePurchase`. On Android, a purchase not acknowledged within 3 days is refunded.
- `restorePurchases()` brings back non-consumables. The package notes that iOS cannot restore consumables without your own server. Another reason to use non-consumable tiers.
- The package suggests verifying purchases. With no server, trust Play's signed result and accept that a rooted phone can fake a cosmetic unlock. That is acceptable for a cosmetic.
- Products must be created in Play Console and the app must be uploaded to a test track before purchases work. Plan this for the release work, not issue 10.
- Dependency rule: the spec wants few, small dependencies. Write a short reason in the pull request.

### Tax, high level (Norway and EU)

- Revenue from tips is income for the developer, even if small. Norwegian rules on hobby versus business income and on VAT registration (the VAT register threshold is NOK 50,000 over 12 months, from general knowledge, not verified here) need a check with Skatteetaten or an accountant.
- For Play Billing sales, Google collects and remits consumer VAT in the EU, so the developer does not charge VAT on those sales.
- A Play developer account that earns money may need to show trader contact details in the EU store listing (EU Digital Services Act). Not verified here. Check Play Console "trader status" before enabling paid products.
- External donation services (Ko-fi and others) have their own tax and fee rules.

## 2. Review incentives

### Google Play

- The ratings policy (User Ratings, Reviews and Installs) says: "Don't offer rewards or incentives for ratings or reviews." Its violation examples include "Asking users to rate your app while offering an incentive". Prompts must be "clear, non-deceptive" and must not force users to rate.
- Unlocking a sticker for a review is exactly this violation. Reward-after-review, reward-for-a-screenshot-of-a-review and "rate us to unlock" are all out.
- In-App Review API: Google's own guide says "The API doesn't indicate whether the user reviewed or not, or even whether the review dialog was shown." So the app cannot detect a review. Any reward "for reviewers" would be honour-system and still a violation.
- API rules: do not ask a question before the prompt ("Do you like the app?"). Do not add a button that triggers the API, because of quota (the prompt may not show). Do not prompt often.

### Apple

- 5.6.1: use the provided API to prompt for reviews. "We will disallow custom review prompts."
- 5.6.3: "Manipulating any element of the App Store customer experience such as charts, search, reviews, or referrals ... is not permitted." Rewarding reviews is manipulation in practice.
- 3.2.2(x): an app must not force users to rate or review to get functionality or content.
- The Apple page text for the rating prompt (three prompts a year, no outcome returned) could not be fetched. Treat as known behaviour, not a quote.

### Compliant playful alternative

- Reward for everyone, based on use and not on reviews: a hidden "night scene" after 14 days, a sticker after the 10th owned mug, a "full shelf" scenery at 50 mugs. State the rule in the app ("Add 10 mugs to unlock the Aurora scene"). This stays free, local and fast, and fits the "no account" rule.
- Ask for a review once, using the official API (Flutter `in_app_review` package wraps both stores), right after a happy moment such as the unlock. Say nothing about the reward being linked to it. A fallback "Rate the app" row in About that opens the store page is fine (no reward).
- Do not show the review prompt on the same screen as the donate button.

## 3. Disclosures for an unofficial fan app

### Rules that matter

- Google Impersonation policy: "Don't imply that your app is related to or authorized by someone that it isn't." Violations include icons, titles and developer names falsely implying a relationship, copying a logo, and apps that "falsely claim to be the official app of an established entity". Using a brand name is not named as a violation by itself. The test is whether users could be misled.
- Google Intellectual Property policy: "If your app uses another party's trademarks in a way that is likely to cause confusion, your app may be suspended." Copyright violations include "Artwork or images from comic books, cartoons ..." and "'fan art' indistinguishable from the original work".
- Apple 4.1(c): "You cannot use another developer's icon, brand, or product name in your app's icon or name, without approval". 5.2.1: no protected third-party material "without permission" and no "misleading ... names, or metadata". 2.3.7: do not pack metadata with trademarked terms.
- The name "Mukihylly", an own icon, own art and no Moomin names in title or icon already fit these rules. The spec's open question 2 (catalog images and rights) is the bigger risk than the wording. Product photos of mugs are copyrighted works of the photographer or the seller. Moomin character art on the mugs is copyrighted by the rights holder. Link to the source rather than copy where possible, and settle this before a real catalog goes live.
- Store listing: keep Moomin and Arabia out of the title, short description, icon, screenshots and keyword fields. If the owner wants the name in the long description for plain description ("for collectors of Arabia mugs"), use it once, factually, next to the disclaimer. Lower risk: avoid it and say "collectible character mugs". This is the owner's call. Say so in the spec.
- Developer name: do not use a brand word.

### AI disclosure

- Google's AI-Generated Content policy covers apps that generate content with AI (chatbots, AI images). It requires in-app reporting of offensive content. It says nothing about disclosing that an app was built with AI tools. Mukihylly generates no AI content, so the policy does not apply.
- Apple has no rule on this either. Its AI items concern AI content creation apps (1.2) and sharing personal data with third-party AI (5.1.2(i)). Mukihylly does neither.
- No law found that requires it for an app built with AI coding agents. The EU AI Act transparency rules concern AI systems that interact with people or generate content, not AI-written source code. Not legal advice.
- So the About note is voluntary. It fits the owner's wish and helps trust. Keep it plain and short. Open source status (spec section 4) can be mentioned too.

### Suggested About screen text (English)

> **About Mukihylly**
> Mukihylly is a free, unofficial fan project for people who collect Arabia character mugs. It is made out of passion, not for profit.
>
> Mukihylly is not affiliated with, endorsed by or sponsored by Arabia, Fiskars, Moomin Characters or any other rights holder. All product names, characters and trademarks belong to their respective owners. They are used only to describe the mugs that collectors own.
>
> The app is built and maintained with the help of AI coding tools, with a human owner who reviews and decides.
>
> Your collection stays on your phone. There is no account and no tracking by this app.
>
> Support the project: tips are optional and never unlock features, only a small extra scene.
> Version, source code and contact: (links)

Notes on the text:
- "no tracking" must be true. Check it against Play Billing and any crash reporting before shipping.
- If the catalog shows images from a source site, add a line "Mug data and images link to their original sources."
- Put the same disclaimer sentence at the end of the Play full description, and in the privacy policy page.

## Sources

Google Play (primary):
- Payments policy: https://support.google.com/googleplay/android-developer/answer/9858738
- Understanding the Payments policy (tips FAQ, Section 4 links): https://support.google.com/googleplay/android-developer/answer/10281818
- Service fees: https://support.google.com/googleplay/android-developer/answer/112622
- User Ratings, Reviews and Installs: https://support.google.com/googleplay/android-developer/answer/9898684
- Impersonation: https://support.google.com/googleplay/android-developer/answer/9888374
- Intellectual Property: https://support.google.com/googleplay/android-developer/answer/9888072
- AI-Generated Content: https://support.google.com/googleplay/android-developer/answer/13985936
- Tax and payments help (EU VAT, merchant of record): https://support.google.com/googleplay/android-developer/answer/138000
- Developer Program Policy overview: https://play.google/developer-content-policy/
- In-App Review API: https://developer.android.com/guide/playcore/in-app-review
- In-App Review, Kotlin and Java guide (no result returned): https://developer.android.com/guide/playcore/in-app-review/kotlin-java

Apple (primary):
- App Review Guidelines (3.1.1, 3.1.1(a), 3.2.1, 3.2.2, 4.1, 5.2.1, 5.6.1, 5.6.3, 2.3.7): https://developer.apple.com/app-store/review/guidelines/
- Requesting App Store reviews (not readable by the fetch tool): https://developer.apple.com/documentation/storekit/requesting-app-store-reviews
- StoreKit external purchase entitlements: https://developer.apple.com/documentation/storekit/external_purchase

Other:
- Flutter `in_app_purchase`: https://pub.dev/packages/in_app_purchase
- Skatteetaten VAT (threshold not confirmed): https://www.skatteetaten.no/en/business-and-organisation/vat-and-duties/vat/

Gaps: the web search tool returned mostly junk, so primary pages were fetched directly. Not verified: US and EEA external-link programmes on Play and the Apple regional entitlement terms, EU trader status, Norwegian tax thresholds, Apple review API page text. These need a check before release.
