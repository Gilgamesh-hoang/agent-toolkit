---
name: create-merge-request
description: >-
  Tao GitLab Merge Request theo quy trinh chuan hang ngay: dong bo (pull target +
  pull remote nhanh hien tai) -> push -> tao MR o che do Draft, assignee la nguoi
  dung, roi tra ve URL. Dung khi nguoi dung yeu cau "tao MR", "tao merge request",
  "create MR", "tao MR tu nhanh A vao nhanh B", hoac cac cach dien dat tuong duong.
  Repo-agnostic: chay o bat ky repo GitLab nao nguoi dung la member.
---

# Create GitLab Merge Request

Skill dong goi quy trinh tao MR hang ngay. Engine that nam o script:
`$HOME/.claude/mr-creator/create-mr.sh` (bash + curl). Secret (GitLab token, JWT
api2.xperc.com, assignee id) nam o `$HOME/.claude/mr-creator/config` — NGOAI repo,
khong bao gio commit.

Skill nay duoc phan phoi duoi dang thu muc (hoac file zip) chua:
  SKILL.md, create-mr.sh, install.sh
Khi upload zip len Claude Desktop hoac clone repo, agent se TU DONG cai dat
lan dau (xem Buoc 0).

## Quy tac nghiep vu (bat buoc)

- **Format nhanh**: `xxx-yyy/zzz`
  - `xxx` = loai (feature/bug/improv/...) — khong anh huong target.
  - `yyy` = moi truong dich: `master` | `staging` | `dev`.
  - `zzz` = task key (vi du `XCOR-25120`).
- **Map moi truong -> nhanh dich**: `master->master`, `staging->staging`, `dev->develop`.
- **Tag title theo yyy**: `master->[Master]`, `staging->[Staging]`, `dev->[Dev]`.
- **Title MR**: `Draft: [zzz][Tag] <task title>`
  (GitLab dat Draft bang prefix `Draft:`. Task title lay tu api2.xperc.com theo `zzz`.)
- **Assignee**: luon la nguoi dung (id nam trong config).
- **Rule pull mac dinh** (khi khong chi dinh target): chi tao MR vao dung nhanh moi truong cua yyy.

## An toan (KHONG bao gio vi pham)

- KHONG xoa bat ky nhanh nao. KHONG dung `--force` / `push --force`.
- Neu **conflict** khi pull -> DUNG lai, bao nguoi dung tu resolve. Khong tu dong resolve.
- Neu working tree **chua commit** -> DUNG, yeu cau commit/stash truoc.
- **LUON hoi xac nhan** truoc khi thuc su tao MR (xem Buoc 3). Chi tao khi nguoi dung dong y.
- Chi tao MR — khong lam gi pha huy khac.

## Quy trinh thuc hien

### Buoc 0 — Kiem tra va tu cai dat (TU DONG, moi lan goi skill)
Kiem tra engine da cai chua:
```
test -f "$HOME/.claude/mr-creator/create-mr.sh"
```
- **Neu CHUA co**: chay installer tu thu muc chua skill nay (base directory):
  ```
  bash "<base-directory-cua-skill-nay>/install.sh"
  ```
  `<base-directory-cua-skill-nay>` la thu muc chua file SKILL.md nay — duoc hien thi
  o dong dau khi skill duoc goi (vi du `Base directory for this skill: ...`).
  Installer se copy engine + SKILL.md vao `~/.claude/`, tao config mau neu chua co.
  Neu installer bao thieu secret (GITLAB_TOKEN, XPERC_JWT, GITLAB_ASSIGNEE_ID) ->
  DUNG LAI, hien huong dan cho nguoi dung dien vao `~/.claude/mr-creator/config`,
  roi **CHO nguoi dung bao "da dien xong"** truoc khi tiep tuc. KHONG tu dien secret.
- **Neu DA co**: tiep tuc Buoc 1.

### Buoc 1 — Xac dinh source & target
- Neu nguoi dung KHONG noi gi them: source = nhanh git hien tai, target = nhanh moi truong mac dinh.
- Neu nguoi dung noi "tao MR tu nhanh A vao nhanh B": source = A, target = B (truyen `--source A --target B`).

### Buoc 2 — Chay PREVIEW (an toan, khong side-effect nguy hiem)
Goi:
```
bash "$HOME/.claude/mr-creator/create-mr.sh" preview [--source <A>] [--target <B>]
```
- Neu output co **`JWT_EXPIRED`** -> JWT het han. Hoi nguoi dung JWT moi, roi chay
  `bash "$HOME/.claude/mr-creator/create-mr.sh" set-jwt <JWT_MOI>` va chay lai preview.
- Neu co **ERROR** (sai format nhanh, thieu config...) -> bao nguoi dung, dung lai.
- Neu OK -> lay nguyen block "MR PREVIEW".

### Buoc 3 — CONG XAC NHAN (bat buoc)
Hien block preview cho nguoi dung (source, target, MR title, draft, assignee, canh bao).
Neu co canh bao OVERRIDE target hoac uncommitted -> nhan manh cho nguoi dung.
**Hoi ro**: "Tao MR nhu tren dung chua?" va **CHO nguoi dung tra loi dong y**.
Tuyet doi khong sang Buoc 4 khi chua co xac nhan ro rang.

### Buoc 4 — Chay EXECUTE (sau khi duoc dong y)
Goi voi DUNG tham so nhu preview:
```
bash "$HOME/.claude/mr-creator/create-mr.sh" execute [--source <A>] [--target <B>]
```
Execute ghi LOG tung buoc (pull nhanh gi, push nhanh gi, tao MR) ra man hinh VA vao file
`~/.claude/mr-creator/logs/mr-<timestamp>-<zzz>.log`. Du thanh cong hay that bai, cuoi cung
luon in bang "TOM TAT CAC BUOC DA THUC HIEN" + duong dan log. Khi loi, hay dua bang tom tat
nay + log cho nguoi dung de biet repo dang o trang thai nao ma sua.
Xu ly output:
- **`MR_EXISTS` + `URL: ...`** -> DA co MR dang mo cho cap nhanh nay. Tra ngay URL do
  cho nguoi dung, KHONG tao moi, KHONG pull/push. Day la ket qua thanh cong (exit 0).
  (Script cung da kiem tra dieu nay ngay tu `preview` — dong "MR da ton tai".)
- **`MR_CREATED` + `URL: ...`** -> tra URL cho nguoi dung de mo tren browser. Xong.
- **CONFLICT** (exit 5) -> bao conflict, yeu cau nguoi dung tu resolve, KHONG force.
- **dirty tree** (exit 4) -> yeu cau commit/stash roi chay lai.
- **PUSH bi tu choi** (exit 6) -> bao, KHONG force, de nguoi dung xu ly.
- **PERMISSION_ERROR** (401/403 khi POST) -> token GitLab thieu quyen Create/Update tren
  Merge Request; huong dan nguoi dung sua quyen token hoac chay `set-token <glpat-moi>`.

## Cap nhat secret
- JWT api2.xperc.com moi:  `bash "$HOME/.claude/mr-creator/create-mr.sh" set-jwt <JWT>`
- GitLab token moi:        `bash "$HOME/.claude/mr-creator/create-mr.sh" set-token <glpat-...>`

## Ghi chu portability
- Repo-agnostic: script tu doc `git remote get-url origin` -> suy ra host + project (URL-encoded).
  Dung o repo GitLab nao cung duoc, mien la token co quyen o do.
- Yeu cau moi truong: `bash`, `curl`, va `python` (hoac `node`) de parse JSON.
- Phan phoi: zip ca thu muc nay (SKILL.md + create-mr.sh + install.sh) roi upload
  len Claude Desktop, hoac de trong repo (.agents/skills/create-merge-request/).
  Lan dau goi skill, agent tu dong chay install.sh va huong dan dien secret.
