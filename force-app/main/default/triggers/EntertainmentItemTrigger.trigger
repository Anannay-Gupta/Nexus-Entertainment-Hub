trigger EntertainmentItemTrigger on Entertainment_Item__c (before insert, before update, before delete) {
    NexusCatalogueHandler.prepare(Trigger.isDelete ? Trigger.old : Trigger.new, Trigger.oldMap, Trigger.isDelete);
}
