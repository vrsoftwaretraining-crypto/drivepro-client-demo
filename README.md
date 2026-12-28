# DrivePro

## Deployment

For the Render + Firebase Hosting + Firebase Auth/Firestore + Cloudinary deployment pattern, follow [`docs/DEPLOY_RENDER_FIREBASE_CLOUDINARY.md`](docs/DEPLOY_RENDER_FIREBASE_CLOUDINARY.md). Keep provider secrets in Render Environment; do not commit credentials.


Storage providers: `STORAGE_PROVIDER=cloudinary` (default), `firebase_storage`, or `s3` (Cloudflare R2 / S3-compatible). See `docs/DEPLOY_RENDER_FIREBASE_CLOUDINARY.md` for Render and R2 environment configuration. For a fresh Nari Shakthi-style deployment, keep `DATABASE_PROVIDER=firestore`, `AUTH_PROVIDER=firebase`, and `STORAGE_PROVIDER=cloudinary`. PostgreSQL cutover is not yet certified until the remaining Firebase paths and workflows are fully migrated and tested.

## తెలుగు Production Deployment

docs/PRODUCTION_DEPLOYMENT_TELUGU.mdలో Render, Firebase Hosting, Cloudinary, Brevo/Twilio setup మరియు Render URL మారినప్పుడు తిరిగి build/deploy చేసే దశలు ఉన్నాయి.
