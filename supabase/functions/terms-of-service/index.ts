// 1. Use the standard, modern Deno entry point
declare const Deno: any;

Deno.serve(async (req: Request) => {
  const html = `<!DOCTYPE html>
<html lang="en">
<head>
    <meta charset="UTF-8">
    <meta name="viewport" content="width=device-width, initial-scale=1.0">
    <title>Terms of Service - FlexiTrack</title>
    <style>
        :root {
            --primary-color: #6366f1;
            --background-color: #f8fafc;
            --surface-color: #ffffff;
            --text-main: #0f172a;
            --text-muted: #475569;
            --border-color: #e2e8f0;
        }
        body {
            font-family: -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, sans-serif;
            background-color: var(--background-color);
            color: var(--text-main);
            line-height: 1.6;
            margin: 0;
            padding: 40px 20px;
        }
        .container {
            max-width: 800px;
            margin: 0 auto;
            background: var(--surface-color);
            padding: 40px;
            border-radius: 16px;
            box-shadow: 0 4px 6px -1px rgba(0, 0, 0, 0.05);
            border: 1px solid var(--border-color);
        }
        .header { border-bottom: 2px solid var(--border-color); padding-bottom: 20px; margin-bottom: 30px; }
        .logo { font-size: 24px; font-weight: 800; color: var(--primary-color); text-transform: uppercase; margin-bottom: 8px; }
        h1 { font-size: 28px; margin: 0; }
        .last-updated { font-size: 14px; color: var(--text-muted); margin-top: 8px; }
        h2 { font-size: 20px; margin-top: 32px; border-bottom: 1px solid var(--border-color); padding-bottom: 8px; }
        p, li { color: var(--text-muted); font-size: 15px; }
        ul { padding-left: 20px; }
        .highlight-box { background-color: #f1f5f9; border-left: 4px solid var(--primary-color); padding: 16px; margin: 20px 0; border-radius: 0 8px 8px 0; }
        footer { margin-top: 50px; text-align: center; font-size: 13px; color: var(--text-muted); border-top: 1px solid var(--border-color); padding-top: 20px; }
    </style>
</head>
<body>
<div class="container">
    <div class="header">
        <div class="logo">🚀 FlexiTrack</div>
        <h1>Terms of Service</h1>
        <div class="last-updated">Last Updated: June 16, 2026</div>
    </div>
    <p>Welcome to FlexiTrack. Please read these Terms of Service ("Terms") carefully before using the FlexiTrack mobile application.</p>
    <h2>1. Acceptance of Terms</h2>
    <p>By downloading, installing, or using the Service, you agree to be bound by these Terms and our Privacy Policy.</p>
    <h2>2. Accounts and Data Security</h2>
    <p>When you create an account with us, you guarantee that the information you provide is accurate, complete, and current at all times.</p>
    <h2>3. Subscriptions, Payments, and Trials</h2>
    <div class="highlight-box">
        <p>Current Billing Rates:</p>
        <ul>
            <li><strong>Monthly Subscription:</strong> $3.99 USD per month.</li>
            <li><strong>Annual Subscription:</strong> $33.99 USD per year.</li>
        </ul>
    </div>
    <h3>3.1 Free Trials</h3>
    <p>New accounts may be eligible for a one-time, thirty (30) day free trial of the Pro Tier features. To prevent automatic renewal, you must cancel the subscription at least 24 hours before the trial period expires.</p>
    <h2>4. FlexiCloud Image Storage Policy</h2>
    <p>Pro Tier users have access to cloud backup features ("FlexiCloud") for tracking configurations and associated media fields.</p>
    <h2>5. AI Features and Disclaimer</h2>
    <p>AI Insights are provided strictly for behavioral self-reflection and personal informational purposes. They do not constitute formal medical or professional advice.</p>
    <h2>6. Limitation of Liability</h2>
    <p>In no event shall FlexiTrack be held liable for any indirect, incidental, or consequential damages arising out of your use of the Service.</p>
    <footer>&copy; 2026 FlexiTrack. All rights reserved.</footer>
</div>
</body>
</html>`;

  // 2. Return a pristine Web API Response object with strict headers
  return new Response(html, {
    status: 200,
    headers: {
      "content-type": "text/html; charset=UTF-8",
      "x-content-type-options": "nosniff", // Forces browser to respect the text/html designation
    },
  });
});