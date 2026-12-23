# GLPcompare for iPhone

The iPhone app of [glpcompare.co](https://glpcompare.co): what a person's own GLP-1 medicine and dose costs at each US seller, a reminder before
each refill, and what they spent. SwiftUI, iOS 17 and later, no account and no third-party code.

What a person enters stays on the phone. The app downloads one price file, the same for everyone, and sends nameless counts of how it is used.

- `Sources/`: the app
- `UITests/`: a robot that goes through it, takes the App Store pictures and records the review film
- `scripts/`: today's prices into the app (`take-data.mjs`), the icon (`make-icon.mjs`), and the build on a GitHub Mac (`steps.sh`)
