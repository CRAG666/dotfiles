# Env Dev

## Quick start

This repository is built with [just](https://github.com/casey/just) and links the dotfiles with [GNU Stow](https://www.gnu.org/software/stow/). It is an attempt to set up a minimal environment for development and entertainment on arch linux.

### List of commands

```bash
just --list
```

### New machine

Some files are encrypted with [git-crypt](https://github.com/AGWA/git-crypt); linking aborts while the repo is locked.

```bash
sudo pacman -S --needed git git-crypt just stow
git clone git@github.com:CRAG666/dotfiles.git ~/Git/dotfiles
cd ~/Git/dotfiles
git-crypt unlock
just p53   # or: just l14
just scroll
```

### After a git pull

```bash
just link     # relink every group; Stow aborts without changes on a conflict
just status   # what Stow would add, without touching HOME
just etc-status   # deployed copies of etc/ that differ from the repo
just drift    # packages installed but not declared, and declared but missing
```

### Phone (Termux)

```bash
just phone
```

## Results

### [Scroll](https://github.com/dawsers/scroll)


![Scroll+quickshell](https://github.com/user-attachments/assets/9d75335d-50a1-4a8d-83e3-8d49a8558b1b)

![Scroll show clase](https://github.com/user-attachments/assets/a3829b5d-a3fc-4855-ba65-31114a9fce8a)

### Desktop

If you want to know what I have installed, [click here](./pkglist.txt) to see the complete list

![yazi](https://github.com/user-attachments/assets/60850467-09f0-4c07-b6bb-7c692c0329ba)

![MPV](https://user-images.githubusercontent.com/34254373/233188920-64a25a5a-c5bf-4025-9c73-bc6da579314d.png)
![termusic](https://github.com/user-attachments/assets/c7ce07c9-787e-4282-9607-638781f7f62b)
![impala](https://github.com/user-attachments/assets/dbd34bd9-bea5-41e2-8526-a35634513465)
![Clipboard](https://github.com/user-attachments/assets/3c4ecb10-901c-4276-933f-d56e57e138b3)
![Launcer](https://github.com/user-attachments/assets/755628ed-771e-4952-b30e-d7d1d79791b3)

### Vim(NeoVim)

![show case](https://github.com/user-attachments/assets/3c52ea4b-91d3-4270-b731-2d59b8e4151d)

### Terminal(ghostty, starship, zimfw, rust tools)

![Btop](https://github.com/user-attachments/assets/37d10aaa-4dd4-4439-bd33-a442b6647d9b)

