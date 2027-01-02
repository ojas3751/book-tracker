// E2E テストが使う宛先と、E2E 用の DB にだけ作るユーザー（要件定義書 7.7）。
// ふだんの開発（画面 3001、Rails 3000、DB book_tracker_development）とは分ける

export const WEB_URL = "http://127.0.0.1:3101";
export const API_URL = "http://127.0.0.1:3100";

/** 秘密情報ではない。compose.yaml の api-e2e と .github/workflows/ci.yml の値と同じにする */
export const E2E_OWNER = { loginId: "e2e-owner", password: "e2e-dummy-password" };
