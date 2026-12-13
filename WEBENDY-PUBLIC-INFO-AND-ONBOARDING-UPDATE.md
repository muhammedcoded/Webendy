# Webendy public information and onboarding update

## Included
- The left navigation Earn Money item and the green hero Earn Money button open the same Tasker information modal.
- The Advertise navigation item, hero Promote Now button and advertiser call-to-action open the same Advertiser information modal.
- Tasker modal explains task categories, digital shop, services, affiliate subscriptions, Starter/Premium pricing, current wallet thresholds and payout days.
- Advertiser modal explains campaign formats, how taskers support objectives, campaign setup, funding, moderation, monitoring and limitations.
- Expanded public information pages: About Webendy, How It Works, For Taskers, For Advertisers, Pricing, Affiliate Programme, Terms of Service, Earning Disclaimer, Advertiser Content and Campaign Policy, and Referral Disclaimer.
- Added About, Terms, Earning Disclaimer, Advertiser Policy and Affiliate Programme links to the guest sidebar and footer.
- Kept role-specific signup destinations. Tasker signup uses `/signup?role=tasker`; advertiser signup uses `/signup?role=advertiser`. Login uses the shared login flow, which routes authenticated users according to their account role.

## Important notes
- These legal pages are platform-specific drafts for review, not legal advice. Have qualified counsel review the Terms and policies before treating them as final legal instruments.
- No database migration is included. This update changes the public UI and informational content only.
- Dependencies were not installed in this working copy. A full Next.js build could not be run here. TypeScript syntax checks found no TS parser errors, but a complete typecheck/build remains to be run in the normal development environment after dependencies are installed.
