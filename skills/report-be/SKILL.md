---
name: report-be
description: >-
  Tao Daily Report cuoi ngay de gui leader/team BE: tu dong lay danh sach task
  da lam trong ngay + progress tu api2.xperc.com, va cac Merge Request da tao
  trong ngay tu GitLab (ho tro nhieu repo, nhieu token), render dung format
  [Daily Report] chuan cua team. Ho tro ca WEEKLY report gop nhieu ngay
  (--from/--to). Dung khi nguoi dung noi "tao report", "tao daily report",
  "report cuoi ngay", "report gui leader", "report tuan", "weekly report",
  "report-be".
  CHI tra report trong chat de nguoi dung tu sua va copy — KHONG bao gio tu
  gui Slack/email. (Khac voi skill daily-report cua plugin: skill do tong hop
  session Claude Code, skill nay tao report nghiep vu tu xperc + GitLab.)
---

# Daily Report cho team BE (report-be)

Skill tao Daily Report cuoi ngay theo format chuan cua team. Engine that nam o:
`$HOME/.claude/report-be/daily-report.sh` (bash + curl + python3).
Config RIENG cua tung nguoi (secret, NGOAI repo, khong bao gio commit):
`$HOME/.claude/report-be/config`.

Skill nay duoc phan phoi duoi dang thu muc (hoac zip) chua:
  SKILL.md, daily-report.sh, install.sh
Moi nguoi dung install xong tu dien config cua chinh ho (JWT, token, userId...).

## Format report (chuan dau ra)

```
[Daily Report]
Hôm nay :
* https://xperc.xcorp.app/en/task-mgmt/tasks/XCOR-25114 (100%)
* https://xperc.xcorp.app/en/task-mgmt/tasks/XCOR-24846 (25%)
Ngày mai : https://xperc.xcorp.app/en/task-mgmt/tasks/XCOR-24846
Issue : No
PR: https://gitlab.com/xperc-internal/xcorp-backend/-/merge_requests/10574
```

## Quy tac nghiep vu (bat buoc)

- **Nguon task**: API `user-report-trackings/summary/item?date=<YYYY-MM-DD>&userId=<XPERC_USER_ID>`.
- **"Hom nay"** = TAT CA task da lam trong ngay, kem progress.
  Progress cua 1 task = progressShift MOI NHAT theo (date, time) trong ngay.
- **"Ngay mai"** = cac task chua dat 100% (1 task -> inline; nhieu task -> bullet; khong co -> `No`).
- **"Issue"** = luon `No` — nguoi dung tu sua tay khi can.
- **"PR"** = MR do chinh minh (author_id) TAO trong ngay HOAC MERGE trong ngay, tren cac
  repo da chon; CHI lay MR co tag ticket dang `[ABC-123]` trong title (bo MR sync
  kieu "Merge staging 20260723"); khu trung; sap xep theo thoi gian tao.
  Engine tu thu quet toan cuc (moi project minh la member, can token co quyen user
  [Merge Request: Read]); neu bi tu choi thi dung cac dong `GITLAB_REPO` trong config
  va in `WARN` (repo ngoai config co the bi thieu).
- Ranh gioi "trong ngay" tinh theo gio LOCAL cua may (VN); engine tu doi sang UTC khi goi GitLab.

## An toan (KHONG bao gio vi pham)

- **TUYET DOI KHONG gui report qua Slack/email/bat ky tool/MCP nao.**
  Chi in report trong chat; nguoi dung TU chinh sua va TU copy gui leader.
- KHONG tu y dien/doan secret. Khi JWT/token het han -> hoi nguoi dung.
- KHONG in gia tri JWT/token ra chat (chi noi "da cap nhat").

## Quy trinh thuc hien

### Buoc 0 — Kiem tra va tu cai dat (moi lan goi skill)
```
test -f "$HOME/.claude/report-be/daily-report.sh"
```
- **Neu CHUA co**: chay installer tu base directory cua skill nay:
  ```
  bash "<base-directory-cua-skill-nay>/install.sh"
  ```
  - Output co `CONFIG_INSTALLED` (ban ca nhan co dong goi san config) hoac
    `CONFIG_EXISTS` -> tiep tuc binh thuong.
  - Output co `CONFIG_CREATED` -> DUNG LAI, huong dan nguoi dung dien vao
    `~/.claude/report-be/config`: `XPERC_JWT`, `XPERC_USER_ID`,
    `GITLAB_AUTHOR_ID`, `GITLAB_TOKEN`, cac dong `GITLAB_REPO`.
    **CHO nguoi dung bao "da dien xong"** roi moi tiep tuc. KHONG tu dien secret.
- **Neu DA co**: tiep tuc Buoc 1.

### Buoc 1 — Xac dinh ngay / khoang ngay
- Mac dinh: hom nay (khong can truyen `--date`).
- Nguoi dung noi "hom qua" / ngay cu the -> tinh ra `YYYY-MM-DD`, truyen `--date`.
- Nguoi dung muon BAO CAO TUAN ("report tuan nay", "weekly report", 1 khoang ngay)
  -> dung `--from A --to B` (toi da 31 ngay):
  - "tuan nay"   = thu Hai tuan hien tai -> hom nay
  - "tuan truoc" = thu Hai -> Chu Nhat tuan truoc
  - Range mode tu doi format: `[Weekly Report]` + `Tuần này :` / `Tuần sau :`;
    progress moi task = gia tri MOI NHAT trong ca khoang.

### Buoc 2 — Chon repo (CHI khi config co nhieu hon 1 repo)
```
bash "$HOME/.claude/report-be/daily-report.sh" repos
```
- Ket qua 1 repo -> dung luon, KHONG hoi.
- Ket qua >1 repo -> chay them 2 lenh de dung cau hoi cho thong minh
  (cung tham so ngay voi Buoc 1):
  ```
  bash "$HOME/.claude/report-be/daily-report.sh" scan [--date D | --from A --to B]
  bash "$HOME/.claude/report-be/daily-report.sh" last
  ```
  - `scan` tra ve moi dong `path|N` (N = so MR co tag ticket trong khoang)
    hoac `path|ERR:<http>` neu repo loi.
  - `last` tra ve lua chon repo LAN TRUOC (engine tu luu sau moi lan report).
- **Hoi nguoi dung** chon repo (AskUserQuestion multiSelect):
  - Label kem so MR tu scan, vi du: "xcorp-backend (6 MR)".
  - Repo thuoc ket qua `last` -> ghi chu "(lan truoc)" va uu tien de xuat chon.
    Neu `last` rong -> goi y chon tat ca repo co N > 0.
  - Repo `ERR` -> ghi chu loi trong description.
- Truyen lua chon: `--repos "path1,path2"`.

### Buoc 3 — Tao report
```
bash "$HOME/.claude/report-be/daily-report.sh" report [--date YYYY-MM-DD | --from A --to B] [--repos p1,p2]
```
Xu ly output:
- **`JWT_EXPIRED`** (exit 3) -> engine doc token tu `~/.claude/report-be/.xperc-token` + `.xperc-refresh-token`
  (neu chua co thi dung tam token cua skill daily-task-report / read-ticket) va TU doi access token bang
  refresh token khi het han/sap het han. Chi khi refresh token cung het han moi hien `JWT_EXPIRED`: bao nguoi
  dung TU chay `bash ~/.claude/report-be/xperc-refresh-token.sh` (nhap mat khau), KHONG xin/go mat khau.
  Neu khong co file token thi engine dung `XPERC_JWT` trong config (set-jwt nhu cu).
- **`ERROR`** -> bao nguyen van cho nguoi dung, dung lai.
- **`OK_REPORT`** -> sang Buoc 4.

### Buoc 4 — Tra ket qua trong chat (KHONG gui di dau)
- Lay **NGUYEN VAN** phan noi dung giua dong `===== DAILY REPORT ... =====` va
  `===== END REPORT =====`, dan vao code block ```text``` de nguoi dung copy 1 cham.
- Neu co dong `WARN:` -> liet ke ben duoi code block (vi du: repo loi token,
  muc PR co the thieu, JWT sap het han <2 ngay, ngay nao do bi bo qua).
- Neu report ghi `Hôm nay : No` -> nhac nguoi dung: ngay do chua co tracking data
  tren xperc.
- Hoi nguoi dung co muon chinh gi khong (sua `Issue`, xoa bot MR khong muon bao,
  them task ke hoach ngay mai chua co tren he thong...). Neu co -> in lai ban da
  sua trong code block moi. **Van KHONG gui di dau.**

## Weekly report (thu 6 10h) — "report tuan", "weekly report", "tuan vua roi lam gi"

Day la dinh dang weekly DUY NHAT dung khi nguoi dung noi weekly/report tuan: cau van ngan, khong link,
khong Issue/PR/Bat cap. (Che do `--from/--to` link-only o tren khong dung cho viec nay.)

1. Tuan nay = thu Hai -> hom nay. Chay (them `--repos` neu can, nhu Buoc 2):
   ```
   bash "$HOME/.claude/report-be/week-notes.sh" --from <thu Hai> --to <hom nay>
   ```
   Moi task in: key, progress, `name`, `status`, `description` (400 ky tu dau).
2. Hoi link tuan sau: task chua 100% tu buoc 1 tu dong vao "Tuan sau". Dung AskUserQuestion
   hien cua so cho nguoi dung dan link/key task se lam tuan sau (2 lua chon: "Dan link task" — nguoi dung
   nhap o Other, nhieu link cach nhau dau cach/xuong dong; "De trong, toi tu dien"). Co link thi chay:
   ```
   bash "$HOME/.claude/report-be/week-notes.sh" --keys "<link1> <link2> ..."
   ```
   De trong thi KHONG bia them viec: sau cac task chua xong, them dung 1 dong `- ` de nguoi dung tu dien tay.
3. Viet NHAP, chi 2 muc:
   ```text
   Tuan nay:
   - <1 dong/viec>
   Tuan sau:
   - <1 dong/viec>
   ```
   - Moi dong: tieng Viet, noi viec LAM DUOC gi theo y chinh, KHONG liet ke het chi tiet. Khong ma ticket,
     khong link, khong tien to `[Syrix Chat]`.
   - **Dung chu cua nguoi noi, khong dung chu cua task.** Doc title/description de HIEU viec, roi dien dat lai
     nhu dang noi. Vd task "Let Workspace policy control bot message deletion" -> "cho chinh duoc quyen xoa
     tin nhan bot". Dich sang tieng Viet doi thuong, khong de nguyen cau tieng Anh cua task.
   - **Bot chi tiet, nghe nhu noi chu khong phai doc danh sach.** Nhieu task cung mach (vd 7 quyen cua
     Workspace) gop thanh 1 dong y chinh, vd "lam xong phan lon cac quyen cua Workspace, con Primary Owner".
     1 dong khong liet ke qua ~2-3 y.
   - **Dung ten goi than thuoc**: "may cai quyen", "trang Permissions", "kenh mac dinh", thay vi mo ta day du.
   - **Cau dai ngan khong deu**: xen cau rat ngan ("xong roi", "con dang lam") voi cau dai hon. Khong dong nao
     cung cung do dai/cau truc.
   - Giong NGUOI noi, tu nhien: CHI 1-2 dong trong ca report co "em" (vd "em lam phan...", "em chinh lai..."),
     con lai bat dau thang bang dong tu hoac ten viec ("fix loi...", "them quyen...", "lam not phan...").
     KHONG dong nao cung mo dau bang "em".
   - Khong dau cau cuoi dong, chu dau dong KHONG viet hoa (tru ten rieng/viet tat nhu Workspace, OKR, MCP),
     khong dung dau ngoac don `(...)`.
   - Gop cac task cung 1 mach viec thanh 1 dong. Task chua xong noi bang loi ("dang lam do", "chua xong"),
     khong dung "(dang lam)".
   - Khong chac task lam gi (description trong/mo ho) -> hoi nguoi dung, dung doan.
4. Tra nhap trong code block. CEO yeu cau nguoi dung TU VIET, khong dung AI: noi ro day chi la nhap de
   nguoi dung viet lai bang giong cua minh truoc khi gui. KHONG gui di dau.

Skill doc task bang `read-task.sh` + `xperc-refresh-token.sh` nam ngay trong `~/.claude/report-be/`
(khong phu thuoc skill read-ticket). May moi: chay `install.sh`, roi `bash ~/.claude/report-be/xperc-refresh-token.sh`
de dang nhap 1 lan. Can them `jq`.

## Cap nhat secret / config

- JWT xperc moi:          `bash "$HOME/.claude/report-be/daily-report.sh" set-jwt <JWT>`
- GitLab token mac dinh:  `bash "$HOME/.claude/report-be/daily-report.sh" set-token <glpat-...>`
- Token RIENG cho 1 repo: sua tay dong `GITLAB_REPO=<group/project>|<token>` trong config
- Them repo moi:          them dong `GITLAB_REPO=<group/project>` vao config

## Ghi chu portability

- Config tach RIENG khoi skill nen skill chia se duoc cho nhieu nguoi. Co 2 kieu zip:
  - **Ban TEAM (de share)**: SKILL.md + daily-report.sh + install.sh — KHONG kem config.
    Nguoi nhan chay install.sh (tao config mau) roi tu dien secret cua ho.
  - **Ban CA NHAN**: kem them file `config` (co secret) — installer tu cai vao
    `~/.claude/report-be/config`. CHI dung cho may cua chinh chu, TUYET DOI khong share.
- Yeu cau moi truong: `bash`, `curl`, `python` 3 (hoac `python3`).
- GitLab token chi can quyen doc Merge Request tren repo/group tuong ung
  (fine-grained glpat dung duoc — engine goi endpoint project-level).
