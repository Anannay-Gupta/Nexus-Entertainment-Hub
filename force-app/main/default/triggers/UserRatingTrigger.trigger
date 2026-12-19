trigger UserRatingTrigger on User_Rating__c (before insert, before update) {
    NexusPersonalHandler.prepare(Trigger.new, Trigger.oldMap);
}
