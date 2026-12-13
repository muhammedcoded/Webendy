import Link from 'next/link';
import SiteHeader from '@/components/SiteHeader';

type Section = [string, string];
type PublicPage = { title: string; intro: string; sections: Section[] };

const content: Record<string, PublicPage> = {
  'how-it-works': {
    title: 'How Webendy Works',
    intro: 'Webendy brings digital promotion, task-based earning opportunities, online stores, professional services and a public marketplace together in one ecosystem.',
    sections: [
      ['1. Explore the public platform', 'Anyone can browse published products, discover businesses, view service listings and preview available promotional tasks. Public browsing does not give visitors permission to start tasks, access wallets or use member-only tools.'],
      ['2. Choose how you want to participate', 'People who want to complete promotional work can register as Taskers. Businesses, artists, creators, app owners and website operators can register as Advertisers. These are different workspaces with different tools and responsibilities.'],
      ['3. Taskers choose a membership', 'Taskers select Starter at ₦5,000 per month or Premium at ₦15,000 per month. Membership provides access to the relevant platform features, eligible tasks, digital shop and service features. Premium membership includes access to tasks marked as Premium eligible.'],
      ['4. Advertisers create campaigns', 'Advertisers choose a supported campaign objective, provide the destination and instructions, set the quantity and schedule, review the campaign cost and fund the campaign. Campaigns may be reviewed before they are activated.'],
      ['5. Taskers complete eligible work', 'Taskers review the reward, instructions, eligibility and available slots before accepting a task. Depending on the task type, completion may be checked automatically or require proof and review.'],
      ['6. Task rewards and affiliate commissions', 'Task rewards are credited to the Task Wallet after the required task completion process. Affiliate commissions are separate and arise from qualifying referred users who complete a paid subscription. The two earning types are not combined.'],
      ['7. Build a digital business', 'Members can create a digital shop, publish products and allow interested customers to discover their listings. Members can also publish professional services for customers to find and contact them.'],
      ['8. Withdraw earnings', 'Task withdrawals and affiliate withdrawals have separate balances and payout schedules. Task payouts are scheduled for Fridays, while affiliate payouts are scheduled for Tuesdays. Requests remain subject to the applicable wallet rules, minimums, account checks and processing.'],
      ['9. Use other platform services', 'Members can access additional features such as the Services Marketplace, affiliate programme, news and feeds, messaging and Airtime & Data. Airtime and data purchases use the separate cash balance, not the Task Wallet.'],
    ],
  },
  'for-taskers': {
    title: 'Earn with Webendy',
    intro: 'Webendy gives members access to eligible promotional tasks while also providing tools to build an online shop, offer services and participate in the affiliate programme.',
    sections: [
      ['What is a Tasker?', 'A Tasker is a registered member who chooses to complete eligible promotional activities published by advertisers. Taskers help advertisers achieve defined campaign objectives by carrying out the activity described in each task.'],
      ['Types of earning opportunities', 'Depending on live campaigns, tasks may include watching sponsored videos or Shorts, listening to music, visiting websites, exploring articles, installing or testing apps, testing AI tools, following eligible social pages, sharing business content, completing surveys, testing products, data entry and AI data assignments. The task catalogue changes as advertisers publish campaigns.'],
      ['Understand each task before accepting', 'Task details should explain the activity, reward, instructions, eligibility, available slots, destination and any proof or review requirements. Read the instructions before starting. Only accept tasks you can complete honestly and within the stated conditions.'],
      ['Completion and crediting', 'Complete the activity described in the task. Where the task requires proof or a review, submit the requested information and allow the stated verification process to take place. Rewards are credited to the Task Wallet when the task completion process succeeds.'],
      ['Daily task limits and visibility', 'The platform may apply a daily limit to the number of tasks a member can accept or complete. Reaching that personal limit does not necessarily remove other eligible tasks from the public or member task listings.'],
      ['Starter membership', 'Starter costs ₦5,000 per month. It provides access to eligible all-member tasks and the applicable member features, including digital shop and service capabilities. The current minimum Task Wallet withdrawal for Starter members is ₦2,350, subject to the wallet rules.'],
      ['Premium membership', 'Premium costs ₦15,000 per month. It includes Starter features and access to tasks that advertisers or Webendy mark as Premium eligible. The current minimum Task Wallet withdrawal for Premium members is ₦7,050, subject to the wallet rules.'],
      ['Why is there a subscription?', 'The subscription is for access to Webendy membership features, including the earning opportunity area, digital shop, service listing capabilities and other member tools. It is also intended to distinguish members who have actively joined the platform and are ready to participate in advertiser work. The subscription itself is not an advertiser task reward.'],
      ['Digital shop and services', 'A Tasker can use the shop features to publish products for public discovery and use the Services Marketplace to list professional skills. Product sales and service arrangements are separate from Task Wallet task rewards and are subject to the terms agreed between the buyer and seller or service provider.'],
      ['Affiliate programme', 'Taskers can share a personal referral link. When a person they refer becomes a qualifying subscribed user, the inviter may receive the applicable affiliate commission. A registration without a qualifying paid subscription does not create a payable subscription commission. Affiliate earnings are recorded separately from task earnings.'],
      ['Payout days', 'Task Wallet withdrawals are scheduled for Fridays. Affiliate withdrawals are scheduled for Tuesdays. The applicable minimum withdrawal, account verification, available balance and processing checks still apply. A scheduled payout day is not a promise that every bank will post a transfer at a particular hour.'],
      ['Responsible participation', 'Use one genuine account, follow the instructions, provide truthful proof and do not use bots, fake engagement, duplicate identities or other methods intended to manipulate task verification. Abuse can lead to rejection of activity, reversal of rewards or account restrictions.'],
    ],
  },
  'for-advertisers': {
    title: 'Advertise with Webendy',
    intro: 'Webendy helps businesses, creators and organisations organise promotional campaigns and connect with taskers who can carry out eligible digital activities that support their objectives.',
    sections: [
      ['Who can advertise?', 'Businesses, online sellers, artists, musicians, video creators, website owners, publishers, app developers, software companies and owners of eligible digital products can use Webendy to promote their offerings. Advertisers must have the rights and permissions needed to promote the content, products or destinations they submit.'],
      ['Promote a business or product', 'Introduce a business, product, online shop, service or brand to taskers. Campaigns can be designed to increase discovery, encourage people to visit a store or website, or introduce a product to a relevant audience. A campaign does not guarantee a sale or customer conversion.'],
      ['Promote music and audio', 'Musicians, labels and creators can promote eligible songs, albums, audio releases and music videos. A campaign should identify the correct track or destination, state the required activity and provide clear listening instructions. Webendy cannot guarantee that third-party streaming services will retain plays or count them in a particular way.'],
      ['Promote videos and channels', 'Video creators can promote eligible YouTube videos, Shorts and channels. Campaign instructions should state what taskers are expected to view or discover. Advertisers must not request deceptive comments, false endorsements or other activity that violates the destination platform rules.'],
      ['Promote websites and articles', 'Website owners and publishers can create website visit, article discovery or approved website testing campaigns. Provide a working destination URL and explain whether taskers should read, explore, test a feature or provide feedback. Do not use campaigns to distribute malware, phishing pages or misleading content.'],
      ['Promote apps, software and AI tools', 'App and software owners can invite taskers to install, explore or test eligible products. Include the correct Android or iOS destination, access requirements, supported devices and the feedback or evidence required. Do not ask taskers to share sensitive personal information or bypass app-store security controls.'],
      ['Social and community promotion', 'Where supported, campaigns may ask taskers to discover a social page, follow an account or share a brand post. Advertisers are responsible for ensuring that the requested action is allowed by the relevant social platform and does not require fake accounts, spam or misleading engagement.'],
      ['How to create a campaign', 'Register as an Advertiser and enter the dedicated Advertiser Dashboard. Select a supported task type and objective, add the destination link or campaign asset, write clear instructions, set the quantity and schedule, choose the eligible audience where available, and review the campaign estimate before funding.'],
      ['Campaign funding and task rewards', 'Advertiser campaign payments fund the campaign delivery and the associated eligible task rewards and platform operations under the applicable campaign rules. The final amount and campaign allocation should be reviewed in the campaign checkout before payment. Campaigns are not activated solely because a payment screen was opened. Payment must be verified and any required moderation completed.'],
      ['Review, moderation and activation', 'Campaigns may be checked for clarity, safety, legality, rights to submitted materials and compliance with Webendy policies. Webendy may request edits, reject a campaign or pause delivery where a campaign is incomplete, misleading, unlawful or otherwise unsuitable.'],
      ['Monitor delivery and results', 'The Advertiser Dashboard is the workspace for creating campaigns, viewing campaign status, monitoring available task activity and reviewing supported performance information. Metrics reflect activity recorded by Webendy and are not a guarantee of unique human attention, sales, leads, conversions or long-term engagement on external platforms.'],
      ['Advertiser responsibilities', 'Advertisers must provide accurate campaign descriptions, working links, lawful products and truthful claims. They must have permission to use submitted logos, images, videos, music, trademarks and other materials. Advertisers must comply with applicable law and the terms of the websites, apps and platforms to which campaigns direct taskers.'],
      ['Campaign changes and cancellations', 'A campaign may be editable only while it is in a status that permits changes. Once tasks have been accepted or campaign delivery has started, changes may be restricted to protect taskers who are already working. Any cancellation, unused balance or refund is handled under the campaign status, payment records and applicable refund rules.'],
      ['Advertiser account access', 'Advertisers use a dedicated Advertiser Dashboard. Advertiser access is separate from the Tasker Dashboard. A person who also participates as a Tasker must use the account role and permissions provided by Webendy rather than assuming that advertiser tools are available inside the Tasker workspace.'],
    ],
  },
  'pricing': {
    title: 'Webendy Pricing',
    intro: 'Tasker membership subscriptions and advertiser campaign funding are separate payments for different purposes.',
    sections: [
      ['Starter Tasker membership', '₦5,000 per month. Provides access to eligible all-member tasks and applicable member features, including digital shop and service capabilities.'],
      ['Premium Tasker membership', '₦15,000 per month. Includes Starter features and access to tasks specifically marked as Premium eligible, together with applicable expanded member features.'],
      ['Advertiser campaign budgets', 'Advertiser campaign costs depend on the task format, quantity, reward, campaign schedule and any applicable platform charges. The amount and relevant allocation are presented during campaign setup and checkout before the advertiser confirms payment.'],
      ['Payment verification', 'A subscription or campaign is activated only after the payment has been verified and the relevant account or campaign checks are complete. A payment attempt, pending transaction or incomplete checkout does not itself grant access or activate a campaign.'],
      ['Separate financial records', 'Task rewards, affiliate commissions, advertiser campaign funds, subscriptions and Airtime & Data cash balances are treated as distinct financial activities. They should not be treated as interchangeable wallet balances.'],
    ],
  },
  'affiliate-program': {
    title: 'Webendy Affiliate Programme',
    intro: 'The Webendy Affiliate Programme rewards members for referring people who become qualifying subscribed users. Affiliate commissions are separate from advertiser-funded task rewards.',
    sections: [
      ['How the programme works', 'Members can share their unique referral link or referral identity with people who may benefit from Webendy. When a referred person registers through the recorded referral attribution and completes a qualifying paid Tasker subscription, the referral may become eligible for the applicable commission.'],
      ['Commission amounts', 'The current configured commission is ₦2,000 for a qualifying Starter subscription and ₦6,000 for a qualifying Premium subscription. The qualifying subscription payment must be verified. The member account is the authoritative place to view the commission recorded for a referral.'],
      ['What creates an eligible referral?', 'A click or registration alone does not create a payable subscription commission. The referred person must complete a qualifying subscription payment, and the payment must not be failed, refunded or reversed. Additional account integrity checks may apply.'],
      ['Separate affiliate balance', 'Affiliate commissions are recorded separately from Task Wallet rewards. Task earnings come from eligible advertiser-funded task activity. Affiliate commissions come from qualifying referred users who subscribe to Webendy.'],
      ['Affiliate payout schedule', 'Affiliate withdrawals are scheduled for Tuesdays. Affiliate withdrawals have no minimum withdrawal threshold under the current programme rules, but the commission must be eligible, available and not under review. Bank and payment processing may affect the time funds arrive.'],
      ['Honest referrals', 'Explain Webendy accurately. Do not promise guaranteed income, misrepresent membership benefits, spam people, create duplicate accounts or refer yourself through another identity. Commissions associated with fraudulent, reversed or abusive referrals may be withheld or reversed.'],
    ],
  },
  'about': {
    title: 'About Webendy',
    intro: 'Webendy is a digital ecosystem that brings advertisers, taskers, businesses, service providers and customers together through promotional tasks, earning opportunities and a public marketplace.',
    sections: [
      ['What Webendy is', 'Webendy is designed to connect businesses and creators who need digital promotion with people who are willing to complete clearly described promotional activities. At the same time, it gives members tools to run a digital shop, list professional services, discover products and participate in an affiliate programme.'],
      ['The problem we are trying to solve', 'Many small businesses, independent creators and emerging brands struggle to get their products and content discovered. They may not have a large advertising budget, an established audience or a simple way to organise small promotional activities. At the same time, many people spend time online discovering videos, music, websites, apps and brands but have limited access to structured opportunities to be rewarded for eligible promotional work.'],
      ['Making digital promotion more accessible', 'Webendy aims to provide a structured place where advertisers can describe what they need, set campaign requirements and fund eligible activities. Taskers can browse available opportunities, understand the instructions and reward before participating, and complete work that supports the advertiser objective.'],
      ['Who Taskers are', 'Taskers are members who participate in eligible advertiser campaigns. Depending on the available campaigns, they may watch videos, listen to music, visit websites, explore apps, test AI tools, follow eligible pages, share brand content, complete surveys, test products or perform other digital assignments. Taskers should only accept work they can complete honestly.'],
      ['Where task reward money comes from', 'Task rewards are funded through advertiser campaigns. Advertisers pay to promote their products, services, content, apps, websites or brands. Campaign funding is used according to the campaign rules to support eligible task rewards and the operation and delivery of the platform. Task rewards are not created simply because someone subscribes.'],
      ['Why Taskers pay a subscription', 'A Tasker subscription provides access to the member side of Webendy. This includes access to eligible earning opportunities, digital shop features, service listing capabilities and other platform tools. The membership is intended for people who are ready to participate in the platform and carry out advertiser work when suitable tasks are available. The subscription payment is separate from advertiser campaign funding and does not itself become a task reward.'],
      ['Starter and Premium', 'Starter costs ₦5,000 per month and provides access to eligible all-member tasks and applicable shop and service features. Premium costs ₦15,000 per month and includes Starter features plus access to tasks that are marked as Premium eligible. Task eligibility is displayed according to the campaign and membership rules.'],
      ['Digital shops and services', 'Webendy is not only a task platform. Members can create an online shop and publish products for customers to discover. They can also list professional services, describe what they offer and receive enquiries from interested customers. Product sales and service engagements are separate from task rewards and affiliate commissions.'],
      ['How the affiliate programme is funded', 'Affiliate commissions are linked to qualifying paid subscriptions from referred users. When a referred person completes a qualifying Starter or Premium subscription payment, the inviter may earn the applicable commission under the programme rules. Affiliate commissions are not paid from task rewards and are maintained separately.'],
      ['How payouts work', 'Task Wallet withdrawals are scheduled for Fridays. Affiliate withdrawals are scheduled for Tuesdays. Task and affiliate earnings have separate balances and rules. Current minimum Task Wallet withdrawal thresholds are ₦2,350 for Starter and ₦7,050 for Premium. Affiliate withdrawals currently have no minimum threshold. Requests must meet the applicable eligibility and account checks, and bank processing times can vary.'],
      ['For advertisers', 'Advertisers use Webendy to organise campaigns for businesses, products, music, videos, websites, apps, AI tools and other eligible offerings. They provide campaign objectives, destination links, instructions, quantities and budgets. Taskers then complete eligible activities, and advertisers can monitor campaign delivery in the Advertiser Dashboard.'],
      ['Separate dashboards and responsibilities', 'Taskers and Advertisers have different workspaces. Taskers use the Tasker Dashboard to access tasks, earnings, shops, services and referrals. Advertisers use the Advertiser Dashboard to create and manage campaigns, funding and campaign performance. Public visitors can browse public listings, but member-only features remain restricted.'],
      ['Our approach to trust', 'Webendy aims to make campaign instructions, rewards, membership access and wallet records understandable. Taskers should know what is expected before starting. Advertisers should provide accurate campaign information and lawful content. Both sides are expected to use the platform honestly and respect applicable laws and third-party platform rules.'],
      ['What Webendy does not promise', 'Webendy does not promise a fixed amount of task availability, a particular income, sales, leads, conversions, subscribers or permanent engagement on external platforms. Opportunities depend on active campaigns, member eligibility, task completion and the relevant review process.'],
    ],
  },
  'terms': {
    title: 'Terms of Service',
    intro: 'These Terms of Service explain the conditions for accessing and using Webendy. By creating an account, subscribing, creating a campaign or using public features, you agree to these terms. This page is a platform terms summary and should be reviewed by qualified legal counsel before being treated as a final legal instrument.',
    sections: [
      ['1. About the platform', 'Webendy provides public product, business and service discovery, Tasker membership features, advertiser campaign tools, an affiliate programme and related digital services. Different features may have separate eligibility, payment and usage requirements.'],
      ['2. Eligibility and account registration', 'You must be legally able to enter into an agreement and provide accurate, current registration information. You must keep your email, phone and other account details up to date. Webendy may request additional information to protect accounts, verify transactions or comply with applicable requirements.'],
      ['3. Account security', 'You are responsible for safeguarding your password, transaction PIN, recovery methods and devices. Do not share credentials or allow another person to operate your account in a way that misrepresents who is completing a task or controlling a campaign. Notify Webendy if you suspect unauthorised access.'],
      ['4. Account roles and dashboards', 'Taskers and Advertisers have separate workspaces and permissions. You may only use the features enabled for your account role and status. Public browsing does not grant permission to access member dashboards, private information, campaign management, task execution or wallet functions.'],
      ['5. Tasker subscriptions', 'Starter membership currently costs ₦5,000 per month and Premium membership currently costs ₦15,000 per month. Membership provides access to applicable platform features and tasks according to the selected plan. The membership fee is not a deposit, investment, task reward or guarantee of income. Subscription renewal, expiry, cancellation and payment handling are governed by the options presented during checkout and in the account.'],
      ['6. Task availability and completion', 'Task availability depends on active advertiser campaigns, eligibility, quantity, timing and platform rules. Taskers must read and follow the instructions, complete the actual required activity and submit genuine proof where requested. A task reward is credited after successful completion of the task and any applicable verification or review.'],
      ['7. Task limits and prohibited task conduct', 'Webendy may set daily acceptance limits, task eligibility rules, time limits, evidence requirements and quality controls. Bots, scripts, fake engagement, duplicate accounts, false proof, automated or misleading activity, attempts to bypass verification and collusion are prohibited.'],
      ['8. Task rewards and wallet records', 'Task rewards are funded through eligible advertiser campaigns and recorded in the Task Wallet when the completion requirements are met. Wallet balances are platform records and may be adjusted to correct duplicate credits, reversals, fraud, errors or transactions that were not properly authorised.'],
      ['9. Affiliate programme', 'Affiliate commissions are earned only when a referred user completes a qualifying paid subscription and the referral meets the programme rules. The current configured commission amounts are ₦2,000 for Starter and ₦6,000 for Premium subscriptions. Affiliate commissions are separate from Task Wallet rewards and may be withheld or reversed for failed, refunded, reversed or abusive referrals.'],
      ['10. Advertiser accounts and campaigns', 'Advertisers must provide accurate campaign objectives, lawful content, working destination links, clear instructions and sufficient campaign funding. Advertisers must own or have permission to use all content, music, images, logos, trademarks and other materials they submit. Webendy may review, reject, pause or remove campaigns that breach these terms or applicable policies.'],
      ['11. Campaign delivery and third-party platforms', 'Webendy records campaign and task activity using the systems available to it. Webendy does not control third-party platforms and cannot guarantee that views, follows, likes, installs, plays, subscribers or other engagement will be retained, counted or recognised by an external service. Advertisers and Taskers must comply with the applicable third-party terms.'],
      ['12. Marketplace, products and services', 'Sellers and service providers are responsible for the accuracy of their listings, prices, descriptions, availability, fulfilment, customer communication and compliance with law. Buyers should review details and communicate with sellers or providers before making arrangements. Unless expressly stated otherwise, Webendy is a discovery and connection platform and is not the seller or provider of listed third-party goods and services.'],
      ['13. Airtime and data', 'Airtime and data purchases use the separate cash balance and are not funded from Task Wallet rewards. Network availability, bundle validity, provider response times and reversal handling may depend on the relevant telecommunications or VTU provider.'],
      ['14. Payments, withdrawals and processing', 'Payments and withdrawals are subject to payment provider availability, accurate account details, security checks, applicable wallet thresholds and processing schedules. Task withdrawals are scheduled for Fridays and affiliate withdrawals for Tuesdays under the current programme. A schedule is not a guarantee of a specific bank posting time.'],
      ['15. Refunds, reversals and disputed transactions', 'Refund requests and payment disputes are assessed against the transaction record, campaign or subscription status, applicable payment provider rules and the relevant refund policy. Webendy may reverse duplicate, fraudulent, erroneous or otherwise invalid credits. Nothing in these terms removes rights that cannot lawfully be excluded.'],
      ['16. Prohibited use', 'You must not use Webendy for unlawful activity, fraud, scams, phishing, malware distribution, harassment, discrimination, exploitation, counterfeit goods, deceptive advertising, infringement of intellectual property or any activity that harms other users or the platform.'],
      ['17. Content and intellectual property', 'You retain responsibility for content you upload and must have the necessary rights and permissions. By submitting content, you grant Webendy the limited permission needed to host, display, review and use it to operate the relevant listing, campaign or platform feature. You must not upload content that infringes another person’s rights.'],
      ['18. Moderation and account restrictions', 'Webendy may review content, request changes, restrict features, pause campaigns, withhold disputed transactions or suspend accounts where there is a suspected breach, security risk, fraud, legal issue or harm to users. Where reasonably possible, Webendy may provide an explanation or route to appeal through support.'],
      ['19. Availability and changes', 'Webendy may update, improve, suspend or discontinue features. We aim to keep important information current, but uninterrupted availability cannot be guaranteed. Material changes to these terms will be published on this page. Continued use after an update means you accept the updated terms to the extent permitted by law.'],
      ['20. Disclaimers and limitation', 'The platform is provided subject to availability. Webendy does not guarantee task availability, income, campaign conversions, third-party engagement or uninterrupted operation. To the extent permitted by law, Webendy is not responsible for indirect losses arising from third-party services, user-provided content, network outages or a user’s failure to follow instructions. Nothing here excludes liability that cannot legally be excluded.'],
      ['21. Privacy', 'Personal information is handled according to the Webendy Privacy Policy and applicable law. Users should avoid submitting sensitive personal information in task proof, public listings or campaign materials unless the platform specifically requires it through an appropriate secure process.'],
      ['22. Contact and complaints', 'For account, campaign, payment or safety concerns, contact Webendy through the support options provided on the platform or email support@webendy.com. Include relevant transaction or campaign references, but never send passwords or transaction PINs.'],
    ],
  },
  'earnings-disclaimer': {
    title: 'Earning Disclaimer',
    intro: 'Webendy provides access to eligible promotional tasks and an affiliate programme. This page explains how these opportunities work and what members should understand before subscribing or participating.',
    sections: [
      ['No fixed income promise', 'Webendy does not promise that a member will earn a particular amount, receive a fixed number of tasks or generate a specific income. Opportunities depend on live advertiser campaigns, task quantity, eligibility, timing, membership status and successful completion.'],
      ['Where task rewards come from', 'Task rewards are funded through advertiser campaigns. Advertisers pay to promote their businesses, products, music, videos, apps, websites and other eligible offerings. The campaign funding is allocated under the applicable campaign rules to support task rewards and campaign delivery. Subscription fees are not the source of advertiser task rewards.'],
      ['What a subscription provides', 'A Tasker subscription provides access to the member platform, eligible earning opportunities, digital shop features, service listing capabilities and other membership tools. Starter currently costs ₦5,000 per month and Premium currently costs ₦15,000 per month. Premium provides access to tasks marked as Premium eligible.'],
      ['Completing a task', 'Each task should display its reward and requirements. Members must complete the activity described and submit any required evidence. Rewards are credited after the task completion process succeeds, including any applicable verification or review. Starting a task or opening a destination does not by itself mean the task has been completed.'],
      ['Task availability changes', 'Advertisers may create, pause, complete or end campaigns. A task may become unavailable when its slots are filled, its schedule ends, it is paused or a member no longer meets its eligibility requirements. Task availability is not guaranteed for the full duration of a subscription.'],
      ['Affiliate commissions', 'Affiliate commissions are separate from task rewards. They arise from qualifying referred users who complete paid subscriptions. The current configured commission is ₦2,000 for Starter and ₦6,000 for Premium subscriptions. A referral registration alone does not create a payable commission.'],
      ['Separate balances and payout schedules', 'Task rewards are recorded in the Task Wallet and affiliate commissions are recorded separately. Task withdrawals are scheduled for Fridays and affiliate withdrawals for Tuesdays, subject to the applicable minimums, eligibility checks, available balance and payment processing.'],
      ['Examples are illustrative', 'Any examples, estimated earnings, campaign illustrations or sample calculations are for explanation only. They are not forecasts, promises or guarantees of future results. Actual outcomes vary with available campaigns, completed work, eligibility and applicable rules.'],
      ['Third-party engagement', 'Webendy cannot guarantee that external websites, social networks, app stores or streaming platforms will count, retain or recognise activity in a particular way. Third-party algorithms, policies and reporting systems are outside Webendy’s control.'],
      ['Make an informed decision', 'Review the membership price, features, task requirements, withdrawal rules and current availability before subscribing. Do not subscribe using money needed for essential expenses or on the assumption that a particular reward or income is certain.'],
    ],
  },
  'advertiser-content-policy': {
    title: 'Advertiser Content and Campaign Policy',
    intro: 'This policy explains the standards advertisers must follow when submitting campaigns, assets, destination links and instructions for Webendy taskers.',
    sections: [
      ['Lawful and accurate campaigns', 'Advertisers must promote lawful products, services and content. Campaign descriptions, prices, claims, destination links and instructions must be accurate and must not mislead taskers or the public.'],
      ['Ownership and permissions', 'Advertisers must own or have permission to use submitted images, videos, music, logos, trademarks, software, text and other intellectual property. Do not upload stolen, pirated or unauthorised materials.'],
      ['Clear task instructions', 'Every campaign must explain the required action, destination, eligibility, reward conditions and any evidence or feedback expected. Instructions must not conceal material conditions or ask taskers to perform actions unrelated to the stated campaign.'],
      ['Prohibited campaigns', 'Campaigns involving scams, phishing, malware, illegal goods or services, counterfeit products, deceptive financial claims, hate, harassment, exploitation, non-consensual content or other unlawful activity are prohibited.'],
      ['Reviews and endorsements', 'Advertisers must not ask taskers to publish fake reviews, pretend to have used a product, make claims they cannot verify, impersonate customers or conceal a material relationship where disclosure is required.'],
      ['Third-party platform compliance', 'Campaigns involving YouTube, Instagram, TikTok, Facebook, Spotify, app stores or other third-party destinations must comply with those services’ rules. Webendy does not guarantee that third-party services will retain or count engagement generated by a campaign.'],
      ['Privacy and data collection', 'Campaigns must not ask taskers to disclose passwords, payment card details, transaction PINs, identity documents or unnecessary sensitive personal information. Any legitimate data collection must be lawful, proportionate and clearly explained.'],
      ['Review and enforcement', 'Webendy may request edits, reject, pause, remove or restrict a campaign or advertiser account where content or instructions raise legal, safety, quality or policy concerns. Campaign review does not amount to a guarantee or endorsement of the advertiser or its offering.'],
      ['Advertiser responsibility', 'Advertisers remain responsible for their products, claims, fulfilment, customer support, taxes, licences, destination websites and compliance with applicable laws.'],
    ],
  },
  'referral-disclaimer': {
    title: 'Affiliate and Referral Disclaimer',
    intro: 'Affiliate commissions are conditional rewards connected to qualifying paid subscriptions made by referred users. They are not task rewards and are not guaranteed by sharing a link.',
    sections: [
      ['Referral attribution', 'A referral is attributed using the referral link or identity recorded during registration. A later visit to another referral link does not necessarily replace an existing attribution.'],
      ['Qualifying subscription', 'A commission may become eligible when the referred person completes a verified paid Starter or Premium subscription and meets the programme rules. A click, enquiry or free registration alone does not qualify.'],
      ['Current commission amounts', 'The current configured commission is ₦2,000 for Starter and ₦6,000 for Premium subscriptions. The member account displays the referral record and commission status.'],
      ['Separate affiliate wallet', 'Affiliate commissions are recorded separately from Task Wallet rewards and follow the affiliate payout schedule. Affiliate withdrawals are scheduled for Tuesdays and currently have no minimum withdrawal threshold.'],
      ['Reversals and abuse', 'Failed, refunded, reversed, duplicate, self-referred or fraudulent subscriptions may not qualify. Webendy may withhold or reverse commissions linked to abuse or payment reversals.'],
    ],
  },
};

export default function PublicInfoPage({ slug }: { slug: string }) {
  const page = content[slug] || content.about;
  return (
    <main>
      <SiteHeader />
      <div className="page-shell" style={{ paddingTop: 48, paddingBottom: 80 }}>
        <div className="section-heading">
          <span className="eyebrow">Webendy information</span>
          <h1 style={{ fontSize: 'clamp(30px,5vw,46px)' }}>{page.title}</h1>
          <p>{page.intro}</p>
        </div>
        <div style={{ maxWidth: 960, margin: '35px auto', display: 'grid', gap: 16 }}>
          {page.sections.map(([title, text]) => (
            <section key={title} className="price-card">
              <h2 style={{ fontSize: 19, marginTop: 0 }}>{title}</h2>
              <p style={{ lineHeight: 1.85, color: 'var(--muted)', marginBottom: 0 }}>{text}</p>
            </section>
          ))}
        </div>
        <div style={{ display: 'flex', justifyContent: 'center', gap: 12, flexWrap: 'wrap', textAlign: 'center' }}>
          <Link href="/signup?role=tasker" className="btn btn-primary">Join as a Tasker</Link>
          <Link href="/signup?role=advertiser" className="btn btn-secondary">Join as an Advertiser</Link>
        </div>
      </div>
    </main>
  );
}
