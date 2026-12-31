# Kind: container or service image

An image that others pull and run. Point of no return: the push to the registry, or the tag that
starts it. Steps are those of `ship-release`.

## Facts and state

- The registry, every name the image goes under, and the tag scheme: which tags stay (`1.4.0`) and
  which move (`1.4`, `1`, `latest`). A pre-release must not move `latest`.
- The digest each moving tag points at now. It is the way back: write it down.
  `docker buildx imagetools inspect <image>:<tag>` prints it.
- The platforms the image is built for; what it needs at run time (ports, volumes, settings, the user
  it runs as); its health check.
- Who else takes it: a compose file, a GitHub Action, another image.
- Whether Docker runs on this machine. Without it, the proof runs in a workflow on a branch or pull
  request that builds without pushing, and that starts the image too: a build alone proves little.

## Decisions

Which moving tags this release moves. A change of a port, a volume's layout, a required setting or
the user it runs as is a breaking change.

## The package

The image built from the committed state by the project's file, for every platform it is published
for. Look inside: no secrets in a layer or a build argument, no source or cache that does not
belong there, the version label right, the size against the previous image.

## Proof

1. **Start it as the README says**, copied line by line. It becomes healthy, answers, writes its log
   to the console.
2. Stop it: `docker stop` ends it before the kill after the time limit, and nothing is half written.
3. Start it wrong: a missing setting, a wrong value, a read-only volume, an unreachable neighbour. Each
   gives an error a user can act on, and an exit code that is not 0.
4. As the user and with the rights the docs promise (not root, read-only root file system).
5. Each further platform started once, at least under emulation; say which ones only built.
6. What uses the image runs with the candidate.

**For a pull request**: 1, and 2 to 5 for what the change touches; the log before and after.

## Update from the previous version

Start the previous image, let it write data of real size, stop it, start the new image on the same
volume: the data is there and was upgraded once, not at every start. Then the old image on that
volume again: it works, or the notes say that there is no way back.

## Publish and check

1. After the push, take the digest from the workflow's output and pull by it on a machine or runner
   that has no copy: `docker pull <image>@sha256:<digest>`. A tag can be reused, a digest is one image
   (https://docs.docker.com/dhi/explore/security-concepts/digests/).
2. Start that one; the program reports the new version.
3. Every moving tag points at this digest, on every name and platform. The package is public if it is
   meant to be: pull without a login.

## Go back

Point the moving tags at the digest that was written down:
`docker buildx imagetools create --prefer-index=false --tag <image>:latest <image>@sha256:<old digest>`,
then see that the tag has that digest (without the switch an image for one platform is wrapped and
gets a new one). Users who pinned
the version need a new patch version. On Docker Hub, tags that were set immutable cannot be
overwritten or deleted (https://docs.docker.com/docker-hub/repos/manage/hub-images/immutable-tags/).

## Cannot be undone

- Copies that were pulled, and volumes that the new version upgraded.
- GitHub's registry does not let you delete a public version with more than 5,000 downloads
  (https://docs.github.com/en/packages/learn-github-packages/deleting-and-restoring-a-package).
- A secret in any layer is public: replace it.

## What went wrong before

Not yet run on a real release.
