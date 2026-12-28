# Apply the provider-independent backend patch

1. Back up your current `C:\drivingschool` project.
2. Apply the previous `DrivePro_Complete_Admin_Backup_Restore_Patch.zip` first if it is not already applied.
3. Extract this provider patch over `C:\drivingschool`, preserving the folder structure.
4. In PowerShell:

```powershell
cd C:\drivingschool\functions
npm install
npm run typecheck
npm run build
```

`npm install` refreshes `package-lock.json` for the newly added PostgreSQL driver. Do not run `npm ci` until the regenerated lock file has been committed.

5. For a Render test backend, configure the Render service root to `functions`, build command `npm install && npm run build`, start command `npm start`. Set Firebase service-account JSON as a protected environment variable when Firebase Auth/Firestore is selected.
6. For Firebase Hosting/Functions, deploy the API with `firebase deploy --only functions:api` after setting the documented Functions secrets.
7. Do not change `DATABASE_PROVIDER` to `postgresql` for the live Flutter app until the remaining Flutter repositories have been migrated to `DriveProApiClient` and staging integration tests pass.

This patch adds the backend API/provider foundation and migration tooling. It does not yet convert every legacy Flutter screen from direct Firebase SDK calls to the API contract.
