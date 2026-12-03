# This is an example of Dockerfile that can serve as an image for testing Docker handling in the Deployer
FROM debian:bookworm

RUN apt-get update && apt-get install -y openssh-server
RUN mkdir /var/run/sshd
RUN echo 'root:root_pwd' | chpasswd
RUN sed -i 's/#PermitRootLogin prohibit-password/PermitRootLogin yes/' /etc/ssh/sshd_config

EXPOSE 22
# -e makes sshd log to stderr instead of syslog, so that its logs can be read with `docker logs`
CMD ["/usr/sbin/sshd", "-D", "-e"]
