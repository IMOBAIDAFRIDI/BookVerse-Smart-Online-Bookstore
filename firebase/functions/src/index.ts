// BookVerse Cloud Functions (region asia-south1 / Mumbai).
import { setGlobalOptions } from "firebase-functions/v2";
setGlobalOptions({ region: "asia-south1", maxInstances: 10 });

export { quoteCart, placeOrder, startPayment, cancelOrder, reorder } from "./commerce";
export { initiatePayment, sandboxGatewayAction, paymentGatewayWebhook, checkPaymentStatus, cancelPayment, paymentMaintenance, adminRefundPayment, adminRecheckPayment, adminPaymentStats } from "./payments";
export { pdfAccess, pdfFile, recordReading, myStats } from "./library";
export { onUserCreated, accountEmail, deleteAccount, signOutEverywhere } from "./auth";
export { adminUpsertBook, adminSetFiles, adminUpdateOrderStatus, adminRevokePdf, adminSetRole, adminDashboard, adminSendPush, adminRetryEmail, claimOwnerAdmin, adminSetUserActive, adminRespondComplaint } from "./admin";
export { onEmailQueued, hourlyJobs, onNotificationCreated, onBookUpdated, onReviewCreated, onReviewUpdated, onReviewDeleted } from "./triggers";
export { assistant } from "./assistant";
export { requestRefund, quoteRefundRequest, adminResolveRefund } from "./refunds";
export { adminPublishConfig, adminRollbackConfig } from "./cms";
export { adminDomainOverview, adminDomainCheck, adminDomainStart, adminDomainStatus, adminDomainActivate, adminDomainCancel, adminDomainFromTitle, domainAutoActivate } from "./domains";
export { worldProfile, worldEvent, redeemPoints, worldSetLeaderboard, adminResetPlayer } from "./world";
export { freeReadStart, freeReadRenew, freeReadEnd, freeReadPage } from "./freeRead";
export { bookSeo, sitemap } from "./seo";
export { socialSaveProfile, socialFindPeople, socialFriendRequest, socialFriendRespond, socialBlock, socialSendMessage, socialMarkRead, socialCreateClub, socialJoinClub, socialClubPost, socialReport, adminSocialModerate, socialDeleteClub } from "./social";
